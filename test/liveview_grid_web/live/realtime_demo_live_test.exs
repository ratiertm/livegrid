defmodule LiveviewGridWeb.RealtimeDemoLiveTest do
  use LiveviewGridWeb.ConnCase

  import Phoenix.LiveViewTest

  alias LiveViewGrid.PubSubBridge

  @grid_id "realtime-grid"

  describe "Realtime.enable 통합" do
    test "페이지가 마운트되고 그리드가 렌더링된다", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/realtime-demo")

      assert html =~ "lv-grid"
      assert html =~ "팀원 1"
    end

    test "원격 셀 업데이트가 delta 경로로 반영된다", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/realtime-demo")

      # 구독 등록 완료 동기화 (mount 직후 브로드캐스트 race 방지)
      assert render(view) =~ "팀원 1"

      # 다른 사용자(테스트 프로세스)가 셀을 편집했다고 브로드캐스트
      PubSubBridge.broadcast_cell_update(@grid_id, 1, :name, "원격수정됨", self())

      assert render(view) =~ "원격수정됨"
    end

    test "원격 행 삭제가 반영된다", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/realtime-demo")
      assert render(view) =~ "팀원 3"

      PubSubBridge.broadcast_rows_deleted(@grid_id, [3], self())

      refute render(view) =~ "팀원 3"
    end

    test "로컬 편집이 자동으로 브로드캐스트된다 (broadcast_local)", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/realtime-demo")

      # 같은 토픽 구독 — 브로드캐스트 수신 확인용
      PubSubBridge.subscribe(@grid_id)

      # GridComponent가 부모에게 보내는 알림을 시뮬레이션
      send(view.pid, {:grid_cell_updated, 1, :name, "로컬수정"})

      assert_receive {:grid_event,
                      %{type: :cell_updated, grid_id: @grid_id, row_id: 1, value: "로컬수정"}},
                     1_000
    end

    test "자기 자신이 보낸 이벤트는 무시한다 (echo 방지)", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/realtime-demo")

      # sender가 view 프로세스 자신인 이벤트 — 무시되어야 함
      Phoenix.PubSub.broadcast(
        LiveviewGrid.PubSub,
        "grid:#{@grid_id}",
        {:grid_event,
         %{type: :cell_updated, grid_id: @grid_id, row_id: 1, name: :name,
           field: :name, value: "에코아님", sender: view.pid}}
      )

      refute render(view) =~ "에코아님"
    end
  end

  describe "PubSubBridge 페이로드" do
    test "브로드캐스트 이벤트에 grid_id가 포함된다" do
      PubSubBridge.subscribe("payload-test-grid")
      PubSubBridge.broadcast_cell_update("payload-test-grid", 1, :name, "x", self())

      assert_receive {:grid_event, %{grid_id: "payload-test-grid", type: :cell_updated}}, 1_000
    end
  end
end
