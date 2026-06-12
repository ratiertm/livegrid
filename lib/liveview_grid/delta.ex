defmodule LiveViewGrid.Delta do
  @moduledoc """
  실시간 이벤트를 Grid에 **최소비용**으로 적용하는 모듈.

  `LiveViewGrid.PubSubBridge`가 브로드캐스트한 이벤트를 받아,
  변경이 현재 뷰(정렬/필터/검색/그룹)에 영향을 주는지 판정한 뒤:

  - **영향 없음** → 원본 데이터와 view_cache의 해당 행만 in-place 패치.
    filter→sort→pagination 파이프라인을 **건너뜀** (O(visible) 패치만 수행)
  - **영향 있음** → 데이터 패치 후 캐시 무효화. 다음 렌더링에서 1회만 재계산

  행 추가/삭제는 정렬 위치·페이지 구성이 바뀌므로 항상 캐시를 무효화하지만,
  셀 업데이트(실시간 협업에서 압도적 다수)는 대부분 패치 경로를 탑니다.

  ## 사용 예

      def handle_info({:grid_event, event}, socket) do
        send_update(GridComponent, id: event.grid_id, delta: event)
        {:noreply, socket}
      end

  보통은 직접 쓰기보다 `LiveViewGrid.Realtime.enable/3` 한 줄로 연결합니다.
  """

  alias LiveViewGrid.Grid

  @doc """
  PubSubBridge 이벤트를 Grid에 적용합니다.

  알 수 없는 이벤트 타입(`:rows_saved`, `:user_editing` 등 뷰 데이터와 무관한 타입)은
  Grid를 그대로 반환합니다.
  """
  @spec apply_event(Grid.t(), map()) :: Grid.t()
  def apply_event(grid, %{type: :cell_updated, row_id: row_id, field: field, value: value}) do
    apply_cell_update(grid, row_id, field, value)
  end

  def apply_event(grid, %{type: :row_added, row: row}) when is_map(row) do
    apply_row_added(grid, row)
  end

  def apply_event(grid, %{type: :rows_deleted, row_ids: row_ids}) when is_list(row_ids) do
    apply_rows_deleted(grid, row_ids)
  end

  def apply_event(grid, _event), do: grid

  @doc """
  원격 셀 업데이트를 적용합니다.

  변경 필드가 활성 정렬/필터/검색/그룹에 관여하지 않으면 view_cache를 패치하여
  파이프라인 재실행 없이 다음 렌더링이 캐시를 사용하게 합니다.
  로컬 편집(`Grid.update_cell/4`)과 달리 row_statuses를 변경하지 않습니다 —
  원격 사용자의 변경분은 그쪽 세션이 소유합니다.
  """
  @spec apply_cell_update(Grid.t(), any(), atom(), any()) :: Grid.t()
  def apply_cell_update(%{data_source: {_m, _c}} = grid, _row_id, _field, _value), do: grid

  def apply_cell_update(grid, row_id, field, value) do
    if affects_view?(grid, field) do
      %{grid | data: patch_rows(grid.data, row_id, field, value)}
      |> Grid.invalidate_view_cache()
    else
      # 패치 전 그리드에서 가시 행 확보 — visible_data가 fingerprint를 검증하므로
      # stale 캐시면 여기서 1회 재계산되고, 유효하면 캐시가 그대로 반환된다.
      visible = Grid.visible_data(grid)

      %{grid | data: patch_rows(grid.data, row_id, field, value)}
      |> Grid.put_view_cache(patch_rows(visible, row_id, field, value))
    end
  end

  @doc "원격 행 추가를 적용합니다. 정렬/페이지 위치가 바뀌므로 캐시는 무효화됩니다."
  @spec apply_row_added(Grid.t(), map()) :: Grid.t()
  def apply_row_added(%{data_source: {_m, _c}} = grid, _row), do: grid

  def apply_row_added(grid, row) do
    %{grid | data: [row | grid.data]}
    |> put_in([:state, :pagination, :total_rows], length(grid.data) + 1)
    |> Grid.invalidate_view_cache()
  end

  @doc "원격 행 삭제를 적용합니다. 선택 목록에서도 해당 id를 제거합니다."
  @spec apply_rows_deleted(Grid.t(), list()) :: Grid.t()
  def apply_rows_deleted(%{data_source: {_m, _c}} = grid, _row_ids), do: grid

  def apply_rows_deleted(grid, row_ids) do
    id_set = MapSet.new(row_ids)
    remaining = Enum.reject(grid.data, &MapSet.member?(id_set, &1.id))

    %{grid | data: remaining}
    |> put_in([:state, :pagination, :total_rows], length(remaining))
    |> update_in([:state, :selection, :selected_ids], fn ids ->
      Enum.reject(ids, &MapSet.member?(id_set, &1))
    end)
    |> update_in([:state, :row_statuses], &Map.drop(&1, row_ids))
    |> Grid.invalidate_view_cache()
  end

  @doc """
  Grid 없이 행 리스트만 유지하는 부모 LiveView를 위한 헬퍼.
  이벤트를 행 리스트에 직접 적용합니다.

      all_users = Delta.apply_to_rows(all_users, event)
  """
  @spec apply_to_rows(list(map()), map()) :: list(map())
  def apply_to_rows(rows, %{type: :cell_updated, row_id: row_id, field: field, value: value}) do
    patch_rows(rows, row_id, field, value)
  end

  def apply_to_rows(rows, %{type: :row_added, row: row}), do: [row | rows]

  def apply_to_rows(rows, %{type: :rows_deleted, row_ids: row_ids}) do
    id_set = MapSet.new(row_ids)
    Enum.reject(rows, &MapSet.member?(id_set, &1.id))
  end

  def apply_to_rows(rows, _event), do: rows

  @doc """
  변경 필드가 현재 뷰의 행 구성(필터 결과·순서·그룹)에 영향을 주는지 판정합니다.

  보수적으로 동작합니다 — 확신이 없으면 `true`(재계산)를 반환하여
  stale 뷰가 생기지 않게 합니다.
  """
  @spec affects_view?(Grid.t(), atom()) :: boolean()
  def affects_view?(%{state: state}, field) do
    sort_field?(state.sort, field) or
      Map.has_key?(state.filters, field) or
      state.global_search != "" or
      advanced_filter_field?(state.advanced_filters, field) or
      Map.has_key?(state[:set_filters] || %{}, field) or
      Map.has_key?(state[:multi_filters] || %{}, field) or
      field in (state[:group_by] || []) or
      tree_parent?(state, field) or
      state[:pivot_config] != nil
  end

  defp sort_field?(%{field: sort_field}, field), do: sort_field == field
  defp sort_field?(_, _field), do: false

  defp advanced_filter_field?(%{conditions: conditions}, field) do
    Enum.any?(conditions, fn cond -> Map.get(cond, :field) == field end)
  end

  defp advanced_filter_field?(_, _field), do: false

  defp tree_parent?(%{tree_mode: true, tree_parent_field: parent_field}, field) do
    parent_field == field
  end

  defp tree_parent?(_, _field), do: false

  defp patch_rows(rows, row_id, field, value) do
    Enum.map(rows, fn
      %{id: ^row_id} = row -> Map.put(row, field, value)
      row -> row
    end)
  end
end
