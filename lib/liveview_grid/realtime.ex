defmodule LiveViewGrid.Realtime do
  @moduledoc """
  실시간 협업 Grid를 **한 줄**로 연결하는 모듈.

  `mount/3`에서 `enable/3`을 호출하면:

  1. 해당 grid_id의 PubSub 토픽 구독 (connected 상태에서만)
  2. 원격 변경 이벤트(`{:grid_event, ...}`) 수신 → `LiveViewGrid.Delta`로
     GridComponent에 최소비용 패치 (`send_update` + delta 경로)
  3. 로컬 편집(셀 수정/행 추가/행 삭제) 자동 브로드캐스트

  ## 사용법 (전체 코드)

      defmodule MyAppWeb.OrdersLive do
        use MyAppWeb, :live_view

        def mount(_params, _session, socket) do
          socket = LiveViewGrid.Realtime.enable(socket, "orders-grid")
          {:ok, assign(socket, rows: load_orders())}
        end

        def render(assigns) do
          ~H\"\"\"
          <.live_component module={LiveviewGridWeb.GridComponent}
            id="orders-grid" data={@rows} columns={@columns} />
          \"\"\"
        end
      end

  같은 페이지를 연 모든 사용자에게 편집 내용이 실시간 반영됩니다.

  ## 옵션

  - `:component` — Grid LiveComponent 모듈 (기본: `LiveviewGridWeb.GridComponent`)
  - `:component_id` — `live_component`의 `id` (기본: grid_id와 동일)
  - `:broadcast_local` — 로컬 편집 자동 브로드캐스트 여부 (기본: `true`).
    편집을 DB에 저장하는 등 직접 처리하려면 `false`로 두고
    `handle_info({:grid_cell_updated, ...})`를 구현한 뒤 `PubSubBridge`로 직접 브로드캐스트하세요.

  ## 비용 모델

  원격 셀 업데이트 수신 시 변경 필드가 활성 정렬/필터에 관여하지 않으면
  filter→sort→pagination 파이프라인을 건너뛰고 가시 행만 패치합니다.
  자세한 동작은 `LiveViewGrid.Delta` 문서 참고.
  """

  alias LiveViewGrid.PubSubBridge

  @default_component LiveviewGridWeb.GridComponent

  @doc """
  LiveView socket에 실시간 Grid 연동을 활성화합니다.

  `mount/3`에서 호출하세요. 여러 grid를 쓰면 grid_id별로 한 번씩 호출합니다.
  """
  @spec enable(Phoenix.LiveView.Socket.t(), String.t(), keyword()) :: Phoenix.LiveView.Socket.t()
  def enable(socket, grid_id, opts \\ []) do
    component = Keyword.get(opts, :component, @default_component)
    component_id = Keyword.get(opts, :component_id, grid_id)
    broadcast_local = Keyword.get(opts, :broadcast_local, true)

    if Phoenix.LiveView.connected?(socket) do
      PubSubBridge.subscribe(grid_id)
    end

    Phoenix.LiveView.attach_hook(socket, :"lv_grid_realtime_#{grid_id}", :handle_info, fn
      {:grid_event, %{sender: sender} = event}, socket ->
        cond do
          sender == self() ->
            {:halt, socket}

          Map.get(event, :grid_id, grid_id) != grid_id ->
            {:cont, socket}

          true ->
            Phoenix.LiveView.send_update(component, id: component_id, delta: event)
            {:halt, socket}
        end

      {:grid_cell_updated, row_id, field, value}, socket when broadcast_local ->
        PubSubBridge.broadcast_cell_update(grid_id, row_id, field, value, self())
        {:halt, socket}

      {:grid_row_updated, row_id, changed_values}, socket when broadcast_local ->
        Enum.each(changed_values, fn {field, value} ->
          PubSubBridge.broadcast_cell_update(grid_id, row_id, field, value, self())
        end)

        {:halt, socket}

      {:grid_row_added, row}, socket when broadcast_local ->
        PubSubBridge.broadcast_row_added(grid_id, row, self())
        {:halt, socket}

      {:grid_rows_deleted, row_ids}, socket when broadcast_local ->
        PubSubBridge.broadcast_rows_deleted(grid_id, row_ids, self())
        {:halt, socket}

      _msg, socket ->
        {:cont, socket}
    end)
  end

  @doc "Grid 토픽을 구독합니다. (PubSubBridge 위임)"
  defdelegate subscribe(grid_id), to: PubSubBridge

  @doc "Grid 토픽 구독을 해제합니다. (PubSubBridge 위임)"
  defdelegate unsubscribe(grid_id), to: PubSubBridge
end
