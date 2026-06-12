defmodule LiveviewGridWeb.FilterDemoLive do
  @moduledoc """
  Phase B (v1.2) Filter Advanced Demo
  - Set Filter: 컬럼 값 목록 체크박스 드롭다운 필터
  - Multi Filter: 한 컬럼에 여러 필터 조건 결합
  - Filters Tool Panel: 사이드바에 전체 필터 패널
  - Group Cell Renderer: 그룹 행 전용 렌더러
  """

  use Phoenix.LiveView

  @impl true
  def mount(_params, _session, socket) do
    data = generate_sales_data()

    {:ok,
     assign(socket,
       demo_mode: :set_filter,
       data: data,
       # Set Filter state
       set_filter_field: nil,
       set_filter_values: %{},
       set_filter_active: %{},
       # Multi Filter state
       multi_filter_conditions: %{},
       # Filters Tool Panel state
       show_filters_panel: false,
       panel_filters: %{},
       # Group fields
       group_fields: ""
     )}
  end

  @impl true
  def handle_event("switch_demo", %{"mode" => mode}, socket) do
    {:noreply, assign(socket, demo_mode: String.to_atom(mode))}
  end

  # ── Set Filter Events ──

  @impl true
  def handle_event("open_set_filter", %{"field" => field}, socket) do
    field_atom = String.to_atom(field)
    # 해당 컬럼의 고유 값 목록 추출
    unique_values =
      socket.assigns.data
      |> Enum.map(&Map.get(&1, field_atom))
      |> Enum.uniq()
      |> Enum.sort()

    # 기존 선택 상태 복원 (없으면 모두 선택)
    existing = Map.get(socket.assigns.set_filter_active, field_atom, nil)
    checked_map = if existing do
      existing
    else
      Map.new(unique_values, fn v -> {to_string(v), true} end)
    end

    {:noreply, assign(socket,
      set_filter_field: field_atom,
      set_filter_values: Map.new(unique_values, fn v -> {to_string(v), v} end),
      set_filter_checked: checked_map
    )}
  end

  @impl true
  def handle_event("close_set_filter", _params, socket) do
    {:noreply, assign(socket, set_filter_field: nil)}
  end

  @impl true
  def handle_event("toggle_set_filter_value", %{"value" => value}, socket) do
    checked = socket.assigns[:set_filter_checked] || %{}
    current = Map.get(checked, value, true)
    {:noreply, assign(socket, set_filter_checked: Map.put(checked, value, !current))}
  end

  @impl true
  def handle_event("set_filter_select_all", _params, socket) do
    checked = socket.assigns[:set_filter_checked] || %{}
    all_true = Map.new(checked, fn {k, _v} -> {k, true} end)
    {:noreply, assign(socket, set_filter_checked: all_true)}
  end

  @impl true
  def handle_event("set_filter_deselect_all", _params, socket) do
    checked = socket.assigns[:set_filter_checked] || %{}
    all_false = Map.new(checked, fn {k, _v} -> {k, false} end)
    {:noreply, assign(socket, set_filter_checked: all_false)}
  end

  @impl true
  def handle_event("apply_set_filter", _params, socket) do
    field = socket.assigns.set_filter_field
    checked = socket.assigns[:set_filter_checked] || %{}

    active = Map.put(socket.assigns.set_filter_active, field, checked)
    {:noreply, assign(socket, set_filter_active: active, set_filter_field: nil)}
  end

  @impl true
  def handle_event("clear_set_filter", %{"field" => field}, socket) do
    field_atom = String.to_atom(field)
    active = Map.delete(socket.assigns.set_filter_active, field_atom)
    {:noreply, assign(socket, set_filter_active: active)}
  end

  # ── Multi Filter Events ──

  @impl true
  def handle_event("add_multi_condition", %{"field" => field}, socket) do
    field_atom = String.to_atom(field)
    conditions = socket.assigns.multi_filter_conditions
    field_conditions = Map.get(conditions, field_atom, [])
    new_condition = %{id: System.unique_integer([:positive]), operator: :contains, value: ""}
    updated = Map.put(conditions, field_atom, field_conditions ++ [new_condition])
    {:noreply, assign(socket, multi_filter_conditions: updated)}
  end

  @impl true
  def handle_event("update_multi_condition", params, socket) do
    field_atom = String.to_atom(params["field"])
    cond_id = String.to_integer(params["id"])
    conditions = socket.assigns.multi_filter_conditions
    field_conditions = Map.get(conditions, field_atom, [])

    updated_conditions = Enum.map(field_conditions, fn c ->
      if c.id == cond_id do
        c
        |> maybe_update(:operator, params["operator"])
        |> maybe_update(:value, params["value"])
      else
        c
      end
    end)

    updated = Map.put(conditions, field_atom, updated_conditions)
    {:noreply, assign(socket, multi_filter_conditions: updated)}
  end

  @impl true
  def handle_event("remove_multi_condition", %{"field" => field, "id" => id}, socket) do
    field_atom = String.to_atom(field)
    cond_id = String.to_integer(id)
    conditions = socket.assigns.multi_filter_conditions
    field_conditions = Map.get(conditions, field_atom, [])
    updated_conditions = Enum.reject(field_conditions, &(&1.id == cond_id))
    updated = Map.put(conditions, field_atom, updated_conditions)
    {:noreply, assign(socket, multi_filter_conditions: updated)}
  end

  # ── Filters Tool Panel Events ──

  @impl true
  def handle_event("toggle_filters_panel", _params, socket) do
    {:noreply, assign(socket, show_filters_panel: !socket.assigns.show_filters_panel)}
  end

  @impl true
  def handle_event("panel_filter_change", %{"field" => field, "value" => value}, socket) do
    field_atom = String.to_atom(field)
    panel_filters = Map.put(socket.assigns.panel_filters, field_atom, value)
    {:noreply, assign(socket, panel_filters: panel_filters)}
  end

  @impl true
  def handle_event("clear_panel_filters", _params, socket) do
    {:noreply, assign(socket, panel_filters: %{})}
  end

  # ── Group Events ──

  @impl true
  def handle_event("set_group_fields", %{"fields" => fields}, socket) do
    {:noreply, assign(socket, group_fields: fields)}
  end

  # ── Grid message handlers ──

  @impl true
  def handle_info({:grid_download_file, payload}, socket) do
    {:noreply, push_event(socket, "download_file", payload)}
  end

  @impl true
  def handle_info({:grid_cell_updated, _row_id, _field, _value}, socket), do: {:noreply, socket}
  @impl true
  def handle_info({:grid_save_requested, _changed_rows}, socket),
    do: {:noreply, put_flash(socket, :info, "저장 완료 (데모)")}
  @impl true
  def handle_info({:grid_save_blocked, count}, socket),
    do: {:noreply, put_flash(socket, :error, "검증 오류 #{count}건")}
  @impl true
  def handle_info({:grid_row_added, _row}, socket), do: {:noreply, socket}
  @impl true
  def handle_info({:grid_rows_deleted, _ids}, socket), do: {:noreply, socket}
  @impl true
  def handle_info(:grid_discard_requested, socket), do: {:noreply, socket}

  # ── Helpers ──

  defp maybe_update(map, _key, nil), do: map
  defp maybe_update(map, key, value) when is_atom(key) do
    Map.put(map, key, if(key == :operator, do: String.to_atom(value), else: value))
  end

  defp apply_set_filters(data, set_filter_active) do
    Enum.reduce(set_filter_active, data, fn {field, checked_map}, acc ->
      allowed = checked_map
        |> Enum.filter(fn {_k, v} -> v end)
        |> Enum.map(fn {k, _v} -> k end)
        |> MapSet.new()

      if MapSet.size(allowed) == map_size(checked_map) do
        acc  # 전부 선택 = 필터 없음
      else
        Enum.filter(acc, fn row ->
          val = Map.get(row, field) |> to_string()
          MapSet.member?(allowed, val)
        end)
      end
    end)
  end

  defp apply_multi_filters(data, multi_conditions, columns) do
    Enum.reduce(multi_conditions, data, fn {field, conditions}, acc ->
      active = Enum.filter(conditions, fn c -> c.value != "" end)
      if Enum.empty?(active) do
        acc
      else
        col = Enum.find(columns, fn c -> c[:field] == field end)
        _type = if col, do: col[:filter_type], else: :text

        Enum.filter(acc, fn row ->
          Enum.all?(active, fn c ->
            cell = Map.get(row, field) |> to_string() |> String.downcase()
            query = c.value |> to_string() |> String.downcase() |> String.trim()
            case c.operator do
              :contains -> String.contains?(cell, query)
              :equals -> cell == query
              :starts_with -> String.starts_with?(cell, query)
              :ends_with -> String.ends_with?(cell, query)
              :not_contains -> !String.contains?(cell, query)
              _ -> String.contains?(cell, query)
            end
          end)
        end)
      end
    end)
  end

  defp apply_panel_filters(data, panel_filters) do
    Enum.reduce(panel_filters, data, fn {field, value}, acc ->
      if value == "" or is_nil(value) do
        acc
      else
        query = value |> to_string() |> String.downcase() |> String.trim()
        Enum.filter(acc, fn row ->
          cell = Map.get(row, field) |> to_string() |> String.downcase()
          String.contains?(cell, query)
        end)
      end
    end)
  end

  defp filtered_data(assigns) do
    assigns.data
    |> apply_set_filters(assigns.set_filter_active)
    |> apply_multi_filters(assigns.multi_filter_conditions, sales_columns())
    |> apply_panel_filters(assigns.panel_filters)
  end

  # ── Render ──

  @impl true
  def render(assigns) do
    ~H"""
    <div style="padding: 20px;">
      <h1 style="font-size: 1.5rem; font-weight: 700; margin-bottom: 4px;">
        Phase B: Filter Advanced (v1.2)
      </h1>
      <p style="color: #666; margin-bottom: 20px;">Set Filter, Multi Filter, Filters Tool Panel, Group Cell Renderer</p>

      <!-- Mode Tabs -->
      <div style="display: flex; gap: 8px; margin-bottom: 24px; flex-wrap: wrap;">
        <button
          phx-click="switch_demo"
          phx-value-mode="set_filter"
          style={"padding: 10px 24px; border: 2px solid #2196f3; border-radius: 6px; cursor: pointer; font-weight: 600; #{if @demo_mode == :set_filter, do: "background: #2196f3; color: white;", else: "background: white; color: #2196f3;"}"}
        >
          Set Filter
        </button>
        <button
          phx-click="switch_demo"
          phx-value-mode="multi_filter"
          style={"padding: 10px 24px; border: 2px solid #4caf50; border-radius: 6px; cursor: pointer; font-weight: 600; #{if @demo_mode == :multi_filter, do: "background: #4caf50; color: white;", else: "background: white; color: #4caf50;"}"}
        >
          Multi Filter
        </button>
        <button
          phx-click="switch_demo"
          phx-value-mode="filters_panel"
          style={"padding: 10px 24px; border: 2px solid #ff9800; border-radius: 6px; cursor: pointer; font-weight: 600; #{if @demo_mode == :filters_panel, do: "background: #ff9800; color: white;", else: "background: white; color: #ff9800;"}"}
        >
          Filters Tool Panel
        </button>
        <button
          phx-click="switch_demo"
          phx-value-mode="group_renderer"
          style={"padding: 10px 24px; border: 2px solid #9c27b0; border-radius: 6px; cursor: pointer; font-weight: 600; #{if @demo_mode == :group_renderer, do: "background: #9c27b0; color: white;", else: "background: white; color: #9c27b0;"}"}
        >
          Group Cell Renderer
        </button>
      </div>

      <%= case @demo_mode do %>
        <% :set_filter -> %>
          <%= render_set_filter_demo(assigns) %>
        <% :multi_filter -> %>
          <%= render_multi_filter_demo(assigns) %>
        <% :filters_panel -> %>
          <%= render_filters_panel_demo(assigns) %>
        <% :group_renderer -> %>
          <%= render_group_renderer_demo(assigns) %>
      <% end %>
    </div>
    """
  end

  # ── Set Filter Demo ──

  defp render_set_filter_demo(assigns) do
    filtered = filtered_data(assigns)
    assigns = assign(assigns, :filtered, filtered)

    ~H"""
    <div>
      <div style="margin-bottom: 16px; padding: 16px; background: #e3f2fd; border-radius: 6px; border-left: 4px solid #2196f3;">
        <strong>Set Filter 데모</strong> — 컬럼 헤더의 ▼ 버튼으로 고유 값 체크박스 필터
        <div style="margin-top: 8px; font-size: 13px; color: #555;">
          AG Grid의 Set Filter와 동일 — 컬럼 값 목록에서 체크/해제로 필터링합니다.
        </div>
      </div>

      <!-- Active Set Filters -->
      <%= if map_size(@set_filter_active) > 0 do %>
        <div style="margin-bottom: 12px; display: flex; gap: 8px; flex-wrap: wrap; align-items: center;">
          <span style="font-size: 13px; color: #666;">활성 필터:</span>
          <%= for {field, checked} <- @set_filter_active do %>
            <% active_count = Enum.count(checked, fn {_k, v} -> v end) %>
            <% total_count = map_size(checked) %>
            <span style="display: inline-flex; align-items: center; gap: 4px; padding: 4px 10px; background: #e3f2fd; border: 1px solid #90caf9; border-radius: 16px; font-size: 12px;">
              <strong><%= field %></strong>: <%= active_count %>/<%= total_count %>
              <button
                phx-click="clear_set_filter"
                phx-value-field={field}
                style="border: none; background: none; cursor: pointer; font-size: 14px; color: #1976d2; padding: 0 2px;"
              >✕</button>
            </span>
          <% end %>
        </div>
      <% end %>

      <!-- Custom Grid with Set Filter headers -->
      <div class="lv-grid" style="max-width: 100%;">
        <div class="lv-grid__header">
          <%= for col <- sales_columns() do %>
            <div class="lv-grid__header-cell" style={"width: #{col.width}px; flex: 0 0 #{col.width}px; display: flex; align-items: center; justify-content: space-between;"}>
              <span><%= col.label %></span>
              <%= if col[:filterable] do %>
                <button
                  phx-click="open_set_filter"
                  phx-value-field={col.field}
                  style={"border: none; background: none; cursor: pointer; font-size: 11px; padding: 2px 4px; border-radius: 3px; #{if Map.has_key?(@set_filter_active, col.field), do: "background: #1976d2; color: white;", else: "color: #999;"}"}
                  title={"#{col.label} 필터"}
                >▼</button>
              <% end %>
            </div>
          <% end %>
        </div>

        <div class="lv-grid__body" style="max-height: 500px; overflow-y: auto;">
          <%= for row <- @filtered do %>
            <div class="lv-grid__row">
              <%= for col <- sales_columns() do %>
                <div class="lv-grid__cell" style={"width: #{col.width}px; flex: 0 0 #{col.width}px; #{if col[:align] == :right, do: "text-align: right;", else: ""}"}>
                  <%= format_cell(Map.get(row, col.field), col) %>
                </div>
              <% end %>
            </div>
          <% end %>
        </div>

        <div class="lv-grid__footer" style="padding: 8px 16px; display: flex; justify-content: space-between; border-top: 1px solid #e0e0e0;">
          <span>총 <%= length(@filtered) %>건 (전체 <%= length(@data) %>건)</span>
        </div>
      </div>

      <!-- Set Filter Dropdown Modal -->
      <%= if @set_filter_field do %>
        <div style="position: fixed; inset: 0; z-index: 1000;" phx-click="close_set_filter">
          <div
            style="position: fixed; top: 50%; left: 50%; transform: translate(-50%, -50%); background: white; border: 1px solid #ddd; border-radius: 8px; box-shadow: 0 8px 32px rgba(0,0,0,0.15); padding: 16px; min-width: 280px; max-height: 400px; display: flex; flex-direction: column;"
            phx-click-away="close_set_filter"
          >
            <div style="font-weight: 600; margin-bottom: 12px; padding-bottom: 8px; border-bottom: 1px solid #eee; display: flex; justify-content: space-between; align-items: center;">
              <span><%= @set_filter_field %> 필터</span>
              <button phx-click="close_set_filter" style="border: none; background: none; cursor: pointer; font-size: 16px;">✕</button>
            </div>

            <!-- Select All / Deselect All -->
            <div style="display: flex; gap: 8px; margin-bottom: 8px;">
              <button phx-click="set_filter_select_all" style="flex: 1; padding: 6px; border: 1px solid #ddd; border-radius: 4px; background: white; cursor: pointer; font-size: 12px;">
                전체 선택
              </button>
              <button phx-click="set_filter_deselect_all" style="flex: 1; padding: 6px; border: 1px solid #ddd; border-radius: 4px; background: white; cursor: pointer; font-size: 12px;">
                전체 해제
              </button>
            </div>

            <!-- Value checkboxes -->
            <div style="flex: 1; overflow-y: auto; max-height: 250px;">
              <%= for {label, _original} <- Enum.sort(@set_filter_values) do %>
                <% is_checked = Map.get(@set_filter_checked || %{}, label, true) %>
                <label style="display: flex; align-items: center; gap: 8px; padding: 6px 4px; cursor: pointer; border-radius: 4px; hover: background: #f5f5f5;"
                  phx-click="toggle_set_filter_value" phx-value-value={label}
                >
                  <input type="checkbox" checked={is_checked} style="pointer-events: none;" />
                  <span style="font-size: 13px;"><%= label %></span>
                </label>
              <% end %>
            </div>

            <!-- Apply button -->
            <button
              phx-click="apply_set_filter"
              style="margin-top: 12px; padding: 8px 16px; background: #1976d2; color: white; border: none; border-radius: 6px; cursor: pointer; font-weight: 600; width: 100%;"
            >
              적용
            </button>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  # ── Multi Filter Demo ──

  defp render_multi_filter_demo(assigns) do
    filtered = filtered_data(assigns)
    assigns = assign(assigns, :filtered, filtered)

    ~H"""
    <div>
      <div style="margin-bottom: 16px; padding: 16px; background: #e8f5e9; border-radius: 6px; border-left: 4px solid #4caf50;">
        <strong>Multi Filter 데모</strong> — 한 컬럼에 여러 필터 조건을 결합
        <div style="margin-top: 8px; font-size: 13px; color: #555;">
          AG Grid의 Multi Filter처럼 하나의 컬럼에 AND 조건으로 여러 필터를 적용합니다.
        </div>
      </div>

      <!-- Multi Filter Controls per column -->
      <div style="margin-bottom: 16px; display: flex; gap: 16px; flex-wrap: wrap;">
        <%= for col <- Enum.filter(sales_columns(), & &1[:filterable]) do %>
          <div style="background: white; border: 1px solid #e0e0e0; border-radius: 8px; padding: 12px; min-width: 220px; flex: 1;">
            <div style="font-weight: 600; margin-bottom: 8px; display: flex; justify-content: space-between; align-items: center;">
              <span><%= col.label %></span>
              <button
                phx-click="add_multi_condition"
                phx-value-field={col.field}
                style="border: 1px solid #4caf50; background: white; color: #4caf50; cursor: pointer; padding: 2px 8px; border-radius: 4px; font-size: 12px;"
              >+ 조건</button>
            </div>

            <%= for cond_item <- Map.get(@multi_filter_conditions, col.field, []) do %>
              <div style="display: flex; gap: 4px; margin-bottom: 6px; align-items: center;">
                <select
                  phx-change="update_multi_condition"
                  phx-value-field={col.field}
                  phx-value-id={cond_item.id}
                  name="operator"
                  style="padding: 4px; border: 1px solid #ddd; border-radius: 4px; font-size: 12px; min-width: 80px;"
                >
                  <option value="contains" selected={cond_item.operator == :contains}>포함</option>
                  <option value="equals" selected={cond_item.operator == :equals}>일치</option>
                  <option value="starts_with" selected={cond_item.operator == :starts_with}>시작</option>
                  <option value="ends_with" selected={cond_item.operator == :ends_with}>끝</option>
                  <option value="not_contains" selected={cond_item.operator == :not_contains}>미포함</option>
                </select>
                <input
                  type="text"
                  value={cond_item.value}
                  phx-blur="update_multi_condition"
                  phx-value-field={col.field}
                  phx-value-id={cond_item.id}
                  name="value"
                  placeholder="값..."
                  style="flex: 1; padding: 4px 8px; border: 1px solid #ddd; border-radius: 4px; font-size: 12px;"
                />
                <button
                  phx-click="remove_multi_condition"
                  phx-value-field={col.field}
                  phx-value-id={cond_item.id}
                  style="border: none; background: none; cursor: pointer; color: #f44336; font-size: 14px;"
                >✕</button>
              </div>
            <% end %>

            <%= if Map.get(@multi_filter_conditions, col.field, []) == [] do %>
              <div style="font-size: 12px; color: #999; padding: 4px;">조건 없음</div>
            <% end %>
          </div>
        <% end %>
      </div>

      <!-- Grid -->
      <.live_component
        module={LiveviewGridWeb.GridComponent}
        id="multi-filter-grid"
        data={@filtered}
        columns={sales_columns()}
        options={%{page_size: 50, show_footer: true, debug: false}}
      />
    </div>
    """
  end

  # ── Filters Tool Panel Demo ──

  defp render_filters_panel_demo(assigns) do
    filtered = filtered_data(assigns)
    assigns = assign(assigns, :filtered, filtered)

    ~H"""
    <div style="display: flex; gap: 0;">
      <!-- Filters Side Panel -->
      <div style={"width: #{if @show_filters_panel, do: "280px", else: "0px"}; transition: width 0.3s; overflow: hidden; flex-shrink: 0;"}>
        <div style="width: 280px; background: #fafafa; border-right: 1px solid #e0e0e0; height: 100%; padding: 16px;">
          <div style="font-weight: 700; font-size: 15px; margin-bottom: 16px; display: flex; justify-content: space-between; align-items: center;">
            <span>Filters</span>
            <button phx-click="clear_panel_filters" style="border: none; background: none; cursor: pointer; font-size: 12px; color: #f44336;">초기화</button>
          </div>

          <%= for col <- Enum.filter(sales_columns(), & &1[:filterable]) do %>
            <div style="margin-bottom: 16px;">
              <label style="display: block; font-size: 12px; font-weight: 600; color: #666; margin-bottom: 4px; text-transform: uppercase;">
                <%= col.label %>
              </label>
              <input
                type="text"
                value={Map.get(@panel_filters, col.field, "")}
                phx-keyup="panel_filter_change"
                phx-value-field={col.field}
                phx-debounce="300"
                placeholder={"#{col.label} 검색..."}
                style="width: 100%; padding: 8px 12px; border: 1px solid #ddd; border-radius: 6px; font-size: 13px; box-sizing: border-box;"
              />
              <% active_val = Map.get(@panel_filters, col.field, "") %>
              <%= if active_val != "" and not is_nil(active_val) do %>
                <div style="margin-top: 4px; font-size: 11px; color: #4caf50;">
                  필터 적용중: "<%= active_val %>"
                </div>
              <% end %>
            </div>
          <% end %>

          <div style="margin-top: 16px; padding-top: 12px; border-top: 1px solid #e0e0e0;">
            <div style="font-size: 12px; color: #999;">
              결과: <%= length(@filtered) %>건 / <%= length(@data) %>건
            </div>
          </div>
        </div>
      </div>

      <!-- Main Grid Area -->
      <div style="flex: 1; min-width: 0;">
        <div style="margin-bottom: 16px; padding: 16px; background: #fff3e0; border-radius: 6px; border-left: 4px solid #ff9800;">
          <strong>Filters Tool Panel 데모</strong> — 사이드바에서 전체 필터를 관리
          <div style="margin-top: 8px; font-size: 13px; color: #555;">
            AG Grid의 Filters Tool Panel처럼 왼쪽 패널에서 모든 컬럼의 필터를 한눈에 관리합니다.
          </div>
          <button
            phx-click="toggle_filters_panel"
            style={"margin-top: 8px; padding: 8px 16px; border: 2px solid #ff9800; border-radius: 6px; cursor: pointer; font-weight: 600; #{if @show_filters_panel, do: "background: #ff9800; color: white;", else: "background: white; color: #ff9800;"}"}
          >
            <%= if @show_filters_panel, do: "패널 닫기", else: "Filters Panel 열기" %>
          </button>
        </div>

        <.live_component
          module={LiveviewGridWeb.GridComponent}
          id="panel-filter-grid"
          data={@filtered}
          columns={sales_columns()}
          options={%{page_size: 50, show_footer: true, debug: false}}
        />
      </div>
    </div>
    """
  end

  # ── Group Cell Renderer Demo ──

  defp render_group_renderer_demo(assigns) do
    ~H"""
    <div>
      <div style="margin-bottom: 16px; padding: 16px; background: #f3e5f5; border-radius: 6px; border-left: 4px solid #9c27b0;">
        <strong>Group Cell Renderer 데모</strong> — 그룹 행에 ▶/▼ + 집계값 표시
        <div style="margin-top: 8px; font-size: 13px; color: #555;">
          AG Grid의 Group Cell Renderer처럼 그룹 헤더에 expand/collapse 아이콘과 집계 정보를 표시합니다.
        </div>
        <div style="margin-top: 8px; display: flex; gap: 8px; align-items: center;">
          <label style="font-size: 13px; color: #666;">Group by:</label>
          <button
            phx-click="set_group_fields"
            phx-value-fields="region"
            style={"padding: 4px 12px; border-radius: 4px; cursor: pointer; #{if @group_fields == "region", do: "background: #9c27b0; color: white; border: none;", else: "background: white; border: 1px solid #ddd;"}"}
          >지역</button>
          <button
            phx-click="set_group_fields"
            phx-value-fields="category"
            style={"padding: 4px 12px; border-radius: 4px; cursor: pointer; #{if @group_fields == "category", do: "background: #9c27b0; color: white; border: none;", else: "background: white; border: 1px solid #ddd;"}"}
          >카테고리</button>
          <button
            phx-click="set_group_fields"
            phx-value-fields="region,category"
            style={"padding: 4px 12px; border-radius: 4px; cursor: pointer; #{if @group_fields == "region,category", do: "background: #9c27b0; color: white; border: none;", else: "background: white; border: 1px solid #ddd;"}"}
          >지역 + 카테고리</button>
          <button
            phx-click="set_group_fields"
            phx-value-fields=""
            style={"padding: 4px 12px; border-radius: 4px; cursor: pointer; #{if @group_fields == "", do: "background: #f44336; color: white; border: none;", else: "background: white; border: 1px solid #ddd;"}"}
          >그룹 해제</button>
        </div>
      </div>

      <% group_by_atoms =
        @group_fields |> String.split(",", trim: true) |> Enum.map(&String.to_atom/1) %>

      <.live_component
        module={LiveviewGridWeb.GridComponent}
        id="group-renderer-grid"
        data={@data}
        columns={sales_columns()}
        options={%{
          page_size: 200,
          show_footer: true,
          debug: false,
          group_by: group_by_atoms,
          group_aggregates: %{amount: :sum, quantity: :sum},
          group_cell_renderer: true
        }}
      />
    </div>
    """
  end

  # ── Format Helper ──

  defp format_cell(nil, _col), do: "-"
  defp format_cell(value, %{formatter: :currency}) when is_number(value) do
    LiveViewGrid.Formatter.format(value, :currency)
  end
  defp format_cell(value, %{formatter: :number}) when is_number(value) do
    LiveViewGrid.Formatter.format(value, :number)
  end
  defp format_cell(value, _col), do: to_string(value)

  # ── Column Definitions ──

  defp sales_columns do
    [
      %{field: :id, label: "ID", width: 60, sortable: true},
      %{field: :product, label: "상품명", width: 140, sortable: true, filterable: true},
      %{field: :category, label: "카테고리", width: 100, sortable: true, filterable: true},
      %{field: :region, label: "지역", width: 90, sortable: true, filterable: true},
      %{field: :salesperson, label: "담당자", width: 100, sortable: true, filterable: true},
      %{field: :quantity, label: "수량", width: 80, sortable: true, filterable: true, filter_type: :number, align: :right},
      %{field: :amount, label: "매출액", width: 120, sortable: true, filterable: true, filter_type: :number, align: :right, formatter: :currency},
      %{field: :status, label: "상태", width: 80, sortable: true, filterable: true}
    ]
  end

  # ── Sample Data ──

  defp generate_sales_data do
    products = ["노트북 Pro", "무선 마우스", "기계식 키보드", "27인치 모니터", "USB-C 허브",
                "웹캠 HD", "블루투스 스피커", "외장 SSD 1TB", "태블릿 펜", "도킹 스테이션"]
    categories = ["전자기기", "주변기기", "액세서리", "스토리지", "네트워크"]
    regions = ["서울", "부산", "대구", "인천", "광주", "대전"]
    salespersons = ["김영희", "이철수", "박지민", "최수진", "정민호", "강서연", "조현우", "윤하나"]
    statuses = ["완료", "진행중", "보류", "취소"]

    for i <- 1..60 do
      %{
        id: i,
        product: Enum.random(products),
        category: Enum.random(categories),
        region: Enum.random(regions),
        salesperson: Enum.random(salespersons),
        quantity: Enum.random(1..100),
        amount: Enum.random(10..500) * 10_000,
        status: Enum.at(statuses, rem(i, 4))
      }
    end
  end
end
