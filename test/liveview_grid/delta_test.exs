defmodule LiveViewGrid.DeltaTest do
  use ExUnit.Case, async: true

  alias LiveViewGrid.{Delta, Grid}

  defp build_grid(opts \\ []) do
    data =
      Keyword.get(opts, :data, [
        %{id: 1, name: "Alice", age: 30, team: "A"},
        %{id: 2, name: "Bob", age: 25, team: "B"},
        %{id: 3, name: "Carol", age: 35, team: "A"}
      ])

    Grid.new(
      data: data,
      columns: [
        %{field: :name, label: "이름", sortable: true, filterable: true},
        %{field: :age, label: "나이", sortable: true},
        %{field: :team, label: "팀", filterable: true}
      ],
      options: Keyword.get(opts, :options, %{page_size: 10})
    )
    |> put_in([:state, :pagination, :total_rows], length(data))
  end

  defp cell_event(row_id, field, value) do
    %{type: :cell_updated, row_id: row_id, field: field, value: value, sender: self()}
  end

  describe "apply_cell_update/4 — 뷰에 영향 없는 변경 (패치 경로)" do
    test "데이터와 view_cache가 모두 패치되고 캐시가 유효하게 유지된다" do
      grid = build_grid() |> Grid.materialize()

      updated = Delta.apply_event(grid, cell_event(2, :age, 99))

      # 데이터 패치 확인
      assert Enum.find(updated.data, &(&1.id == 2)).age == 99
      # 캐시가 존재하고 fingerprint가 유효 → visible_data가 캐시를 반환
      assert %{rows: rows} = updated.view_cache
      assert Enum.find(rows, &(&1.id == 2)).age == 99
      assert Grid.visible_data(updated) == rows
    end

    test "visible_data가 파이프라인 재실행 없이 캐시를 사용한다 (sentinel 검증)" do
      grid = build_grid() |> Grid.materialize()
      updated = Delta.apply_event(grid, cell_event(2, :age, 99))

      # 캐시 rows를 sentinel로 교체해도 fingerprint가 유효하므로 그대로 반환되어야 함
      sentinel = [%{id: :sentinel}]
      forged = put_in(updated.view_cache.rows, sentinel)

      assert Grid.visible_data(forged) == sentinel
    end

    test "캐시가 없으면 1회 계산 후 캐시를 생성한다" do
      grid = build_grid()
      refute Map.has_key?(grid, :view_cache)

      updated = Delta.apply_event(grid, cell_event(1, :age, 31))

      assert %{rows: _} = updated.view_cache
      assert Enum.find(Grid.visible_data(updated), &(&1.id == 1)).age == 31
    end

    test "원격 변경은 row_statuses를 변경하지 않는다" do
      grid = build_grid() |> Grid.materialize()
      updated = Delta.apply_event(grid, cell_event(2, :age, 99))

      assert updated.state.row_statuses == %{}
    end
  end

  describe "apply_cell_update/4 — 뷰에 영향 있는 변경 (무효화 경로)" do
    test "정렬 필드 변경 시 캐시가 무효화되고 재정렬된다" do
      grid =
        build_grid()
        |> put_in([:state, :sort], %{field: :age, direction: :asc})
        |> Grid.materialize()

      updated = Delta.apply_event(grid, cell_event(2, :age, 99))

      refute Map.has_key?(updated, :view_cache)
      # Bob(99)이 마지막으로 재정렬
      assert Grid.visible_data(updated) |> List.last() |> Map.get(:id) == 2
    end

    test "필터 활성 필드 변경 시 캐시가 무효화되고 필터가 재적용된다" do
      grid =
        build_grid()
        |> put_in([:state, :filters], %{team: "A"})
        |> Grid.materialize()

      assert length(Grid.visible_data(grid)) == 2

      # Bob의 팀을 A로 변경 → 필터 결과에 포함되어야 함
      updated = Delta.apply_event(grid, cell_event(2, :team, "A"))

      refute Map.has_key?(updated, :view_cache)
      assert length(Grid.visible_data(updated)) == 3
    end

    test "전역 검색 활성 시 모든 셀 변경이 재계산을 유발한다" do
      grid =
        build_grid()
        |> put_in([:state, :global_search], "Ali")
        |> Grid.materialize()

      updated = Delta.apply_event(grid, cell_event(2, :age, 99))

      refute Map.has_key?(updated, :view_cache)
    end
  end

  describe "stale 캐시 안전성" do
    test "materialize 후 로컬 update_cell이 일어나면 캐시는 무효 판정된다" do
      grid = build_grid() |> Grid.materialize()

      # 로컬 편집 — 캐시를 모름
      grid = Grid.update_cell(grid, 1, :age, 77)

      # fingerprint 불일치 → 재계산 결과 반환 (stale 캐시 아님)
      assert Enum.find(Grid.visible_data(grid), &(&1.id == 1)).age == 77
    end

    test "stale 캐시 위에 delta가 와도 올바른 행이 패치된다" do
      grid = build_grid() |> Grid.materialize()
      grid = Grid.update_cell(grid, 1, :age, 77)

      updated = Delta.apply_event(grid, cell_event(2, :age, 88))

      rows = Grid.visible_data(updated)
      assert Enum.find(rows, &(&1.id == 1)).age == 77
      assert Enum.find(rows, &(&1.id == 2)).age == 88
    end
  end

  describe "행 추가/삭제" do
    test "row_added — 데이터에 추가되고 total_rows가 증가하며 캐시는 무효화된다" do
      grid = build_grid() |> Grid.materialize()
      new_row = %{id: 4, name: "Dave", age: 40, team: "C"}

      updated = Delta.apply_event(grid, %{type: :row_added, row: new_row, sender: self()})

      assert Enum.any?(updated.data, &(&1.id == 4))
      assert updated.state.pagination.total_rows == 4
      refute Map.has_key?(updated, :view_cache)
    end

    test "rows_deleted — 데이터/선택목록/row_statuses에서 제거된다" do
      grid =
        build_grid()
        |> put_in([:state, :selection, :selected_ids], [1, 2])
        |> put_in([:state, :row_statuses], %{2 => :updated})
        |> Grid.materialize()

      updated = Delta.apply_event(grid, %{type: :rows_deleted, row_ids: [2], sender: self()})

      refute Enum.any?(updated.data, &(&1.id == 2))
      assert updated.state.selection.selected_ids == [1]
      assert updated.state.row_statuses == %{}
      assert updated.state.pagination.total_rows == 2
    end
  end

  describe "기타 이벤트" do
    test "알 수 없는 타입은 grid를 그대로 반환한다" do
      grid = build_grid()
      assert Delta.apply_event(grid, %{type: :user_editing, sender: self()}) == grid
      assert Delta.apply_event(grid, %{type: :rows_saved, sender: self()}) == grid
    end
  end

  describe "apply_to_rows/2 — 부모 리스트용 헬퍼" do
    test "셀 업데이트/행 추가/행 삭제를 행 리스트에 적용한다" do
      rows = [%{id: 1, name: "Alice"}, %{id: 2, name: "Bob"}]

      patched = Delta.apply_to_rows(rows, cell_event(1, :name, "Alicia"))
      assert Enum.find(patched, &(&1.id == 1)).name == "Alicia"

      added = Delta.apply_to_rows(rows, %{type: :row_added, row: %{id: 3, name: "Carol"}})
      assert length(added) == 3

      removed = Delta.apply_to_rows(rows, %{type: :rows_deleted, row_ids: [2]})
      assert Enum.map(removed, & &1.id) == [1]
    end
  end

  describe "affects_view?/2" do
    test "비활성 상태에서는 어떤 필드도 뷰에 영향 없음" do
      grid = build_grid()
      refute Delta.affects_view?(grid, :name)
      refute Delta.affects_view?(grid, :age)
    end

    test "정렬/필터/그룹 필드는 뷰에 영향 있음" do
      grid = build_grid()

      assert grid
             |> put_in([:state, :sort], %{field: :age, direction: :asc})
             |> Delta.affects_view?(:age)

      assert grid
             |> put_in([:state, :filters], %{name: "A"})
             |> Delta.affects_view?(:name)

      assert grid
             |> put_in([:state, :group_by], [:team])
             |> Delta.affects_view?(:team)

      # 관여하지 않는 필드는 여전히 false
      refute grid
             |> put_in([:state, :sort], %{field: :age, direction: :asc})
             |> Delta.affects_view?(:name)
    end
  end
end
