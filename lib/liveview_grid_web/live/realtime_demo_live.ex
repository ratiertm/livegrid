defmodule LiveviewGridWeb.RealtimeDemoLive do
  @moduledoc """
  실시간 협업 Grid 데모 — `LiveViewGrid.Realtime` 1줄 차용 예제.

  `mount`의 `Realtime.enable/2` 한 줄이 전부입니다:
  - 같은 페이지를 연 모든 브라우저에 편집 내용이 실시간 반영
  - 변경 필드가 정렬/필터에 관여하지 않으면 파이프라인 재실행 없이 해당 행만 패치

  두 개의 브라우저 창에서 `/realtime-demo`를 열고 셀을 편집해보세요.
  """

  use Phoenix.LiveView

  alias LiveViewGrid.Realtime

  @grid_id "realtime-grid"

  @impl true
  def mount(_params, _session, socket) do
    socket = Realtime.enable(socket, @grid_id)

    {:ok, assign(socket, grid_id: @grid_id, rows: seed_rows(), columns: columns())}
  end

  # Grid가 보내는 기타 메시지 (download, save 등) — 데모에서는 무시
  @impl true
  def handle_info({:grid_download_file, payload}, socket) do
    {:noreply, push_event(socket, "download_file", payload)}
  end

  @impl true
  def handle_info(_msg, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <div style="padding: 20px;">
      <h1 style="font-size: 1.5rem; font-weight: 700; margin-bottom: 4px;">
        Realtime Collaboration (최소비용 갱신)
      </h1>
      <p style="color: #666; margin-bottom: 20px;">
        <code>LiveViewGrid.Realtime.enable(socket, "realtime-grid")</code> 한 줄로 연결된 실시간 협업 그리드
      </p>

      <div style="margin-bottom: 16px; padding: 16px; background: #e8f5e9; border-radius: 6px; border-left: 4px solid #4caf50;">
        <strong>사용 방법</strong> — 이 페이지를 브라우저 창 2개로 열고 셀을 더블클릭해 편집해보세요.
        <div style="margin-top: 8px; font-size: 13px; color: #555;">
          편집한 값이 다른 창에 즉시 반영됩니다. 변경된 필드가 활성 정렬/필터에 관여하지 않으면
          filter→sort→pagination 파이프라인을 건너뛰고 해당 행만 패치합니다 (<code>LiveViewGrid.Delta</code>).
        </div>
      </div>

      <details style="margin-bottom: 20px; background: #f5f5f5; border-radius: 6px; padding: 12px 16px;">
        <summary style="cursor: pointer; font-weight: 600;">차용 코드 전체 보기 (LiveView 1개, 3줄 핵심)</summary>
        <pre style="margin-top: 8px; font-size: 12px; overflow-x: auto;"><code>def mount(_params, _session, socket) do
      socket = LiveViewGrid.Realtime.enable(socket, "realtime-grid")   # ← 구독 + 수신 + 브로드캐스트 자동
      {:ok, assign(socket, rows: load_rows(), columns: columns())}
    end

    def render(assigns) do
      ~H'''
      &lt;.live_component module={LiveviewGridWeb.GridComponent}
        id="realtime-grid" data={@rows} columns={@columns} /&gt;
      '''
    end</code></pre>
      </details>

      <.live_component
        module={LiveviewGridWeb.GridComponent}
        id={@grid_id}
        data={@rows}
        columns={@columns}
        options={%{page_size: 20, show_footer: true}}
      />
    </div>
    """
  end

  defp columns do
    [
      %{field: :id, label: "ID", width: 60, sortable: true},
      %{field: :name, label: "이름", width: 120, sortable: true, editable: true, filterable: true},
      %{field: :team, label: "팀", width: 100, sortable: true, editable: true, filterable: true},
      %{field: :task, label: "담당 업무", width: 200, editable: true},
      %{field: :progress, label: "진행률(%)", width: 100, editable: true, align: :right, filter_type: :number},
      %{field: :note, label: "메모", width: 220, editable: true}
    ]
  end

  defp seed_rows do
    teams = ["플랫폼", "프론트엔드", "데이터", "QA"]
    tasks = ["API 설계", "그리드 개선", "배포 자동화", "성능 측정", "버그 수정", "문서 작성"]

    for i <- 1..30 do
      %{
        id: i,
        name: "팀원 #{i}",
        team: Enum.at(teams, rem(i, 4)),
        task: Enum.at(tasks, rem(i, 6)),
        progress: rem(i * 17, 101),
        note: ""
      }
    end
  end
end
