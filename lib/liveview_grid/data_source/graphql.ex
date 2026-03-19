defmodule LiveViewGrid.DataSource.GraphQL do
  @moduledoc """
  GraphQL-based data source adapter.

  Fetches grid data via GraphQL queries, supporting filtering, sorting, and pagination.

  ## Config

      %{
        endpoint: "https://api.example.com/graphql",
        query: "query ListUsers($filter: UserFilter, $sort: SortInput, $page: Int, $pageSize: Int) { users(filter: $filter, sort: $sort, page: $page, pageSize: $pageSize) { data { id name email } total filtered } }",
        data_path: ["users", "data"],
        total_path: ["users", "total"],
        filtered_path: ["users", "filtered"],
        headers: %{"Authorization" => "Bearer token"},
        # Optional: mutations for CRUD
        insert_mutation: "mutation CreateUser($input: CreateUserInput!) { createUser(input: $input) { id name email } }",
        update_mutation: "mutation UpdateUser($id: ID!, $input: UpdateUserInput!) { updateUser(id: $id, input: $input) { id name email } }",
        delete_mutation: "mutation DeleteUser($id: ID!) { deleteUser(id: $id) { success } }",
        insert_data_path: ["createUser"],
        update_data_path: ["updateUser"]
      }

  ## Variable Mapping

  Grid state is automatically mapped to GraphQL variables:
  - Filters → `$filter` variable (map of field → value)
  - Sort → `$sort` variable (%{field: field, direction: "asc"|"desc"})
  - Pagination → `$page`, `$pageSize` variables
  - Global search → `$search` variable
  """

  @behaviour LiveViewGrid.DataSource

  @default_headers %{"Content-Type" => "application/json"}

  # ── Fetch ──

  @doc """
  GraphQL 쿼리로 데이터를 조회한다.
  필터, 정렬, 페이지네이션을 GraphQL 변수로 매핑하여 전송한다.
  """
  @impl true
  @spec fetch_data(map(), map(), map(), list()) ::
          {list(map()), non_neg_integer(), non_neg_integer()}
  def fetch_data(config, state, options, columns) do
    variables = build_variables(state, options, columns)

    case execute_query(config, config.query, variables) do
      {:ok, data} ->
        rows = get_in_path(data, config[:data_path] || ["data"])
        total = get_in_path(data, config[:total_path] || ["total"]) || length(rows)
        filtered = get_in_path(data, config[:filtered_path] || ["filtered"]) || total
        {rows || [], total, filtered}

      {:error, _reason} ->
        {[], 0, 0}
    end
  end

  # ── Insert ──

  @doc "GraphQL mutation으로 새 행을 추가한다."
  @impl true
  @spec insert_row(map(), map()) :: {:ok, map()} | {:error, any()}
  def insert_row(config, row_data) do
    mutation = config[:insert_mutation]

    if mutation do
      variables = %{"input" => row_data}

      case execute_query(config, mutation, variables) do
        {:ok, data} ->
          result = get_in_path(data, config[:insert_data_path] || ["createRow"])
          {:ok, result || row_data}

        {:error, reason} ->
          {:error, reason}
      end
    else
      {:error, :mutation_not_configured}
    end
  end

  # ── Update ──

  @doc "GraphQL mutation으로 행을 수정한다."
  @impl true
  @spec update_row(map(), any(), map()) :: {:ok, map()} | {:error, any()}
  def update_row(config, row_id, changes) do
    mutation = config[:update_mutation]

    if mutation do
      variables = %{"id" => row_id, "input" => changes}

      case execute_query(config, mutation, variables) do
        {:ok, data} ->
          result = get_in_path(data, config[:update_data_path] || ["updateRow"])
          {:ok, result || changes}

        {:error, reason} ->
          {:error, reason}
      end
    else
      {:error, :mutation_not_configured}
    end
  end

  # ── Delete ──

  @doc "GraphQL mutation으로 행을 삭제한다."
  @impl true
  @spec delete_row(map(), any()) :: :ok | {:error, any()}
  def delete_row(config, row_id) do
    mutation = config[:delete_mutation]

    if mutation do
      variables = %{"id" => row_id}

      case execute_query(config, mutation, variables) do
        {:ok, _data} -> :ok
        {:error, reason} -> {:error, reason}
      end
    else
      {:error, :mutation_not_configured}
    end
  end

  # ── Private: Query Execution ──

  defp execute_query(config, query, variables) do
    endpoint = config.endpoint
    headers = Map.merge(@default_headers, config[:headers] || %{})

    body =
      Jason.encode!(%{
        "query" => query,
        "variables" => variables
      })

    case Req.post(endpoint, body: body, headers: Map.to_list(headers)) do
      {:ok, %{status: 200, body: %{"data" => data}}} ->
        {:ok, data}

      {:ok, %{status: 200, body: %{"errors" => errors}}} ->
        {:error, {:graphql_errors, errors}}

      {:ok, %{status: status, body: body}} ->
        {:error, {:http_error, status, body}}

      {:error, reason} ->
        {:error, {:request_failed, reason}}
    end
  end

  # ── Private: Variable Building ──

  defp build_variables(state, options, columns) do
    %{}
    |> add_pagination_vars(state, options)
    |> add_sort_vars(state)
    |> add_filter_vars(state, columns)
    |> add_search_var(state)
  end

  defp add_pagination_vars(vars, state, options) do
    page = get_in(state, [:pagination, :current_page]) || 1
    page_size = Map.get(options, :page_size, 20)

    # Support cursor-based pagination
    cursor = get_in(state, [:pagination, :cursor])

    if cursor do
      Map.merge(vars, %{"cursor" => cursor, "pageSize" => page_size})
    else
      Map.merge(vars, %{"page" => page, "pageSize" => page_size})
    end
  end

  defp add_sort_vars(vars, state) do
    case state[:sort] do
      %{field: field, direction: dir} when not is_nil(field) ->
        Map.put(vars, "sort", %{
          "field" => to_string(field),
          "direction" => to_string(dir)
        })

      _ ->
        vars
    end
  end

  defp add_filter_vars(vars, state, columns) do
    filters = state[:filters] || %{}

    filter_map =
      filters
      |> Enum.reject(fn {_k, v} -> v == "" or is_nil(v) end)
      |> Enum.map(fn {field, value} ->
        col = Enum.find(columns, fn c -> c[:field] == field end)
        type = if col, do: col[:type], else: :string
        {to_string(field), cast_filter_value(value, type)}
      end)
      |> Map.new()

    if map_size(filter_map) > 0 do
      Map.put(vars, "filter", filter_map)
    else
      vars
    end
  end

  defp add_search_var(vars, state) do
    case state[:global_search] do
      nil -> vars
      "" -> vars
      search -> Map.put(vars, "search", search)
    end
  end

  defp cast_filter_value(value, :number) when is_binary(value) do
    case Float.parse(value) do
      {num, ""} -> num
      _ -> value
    end
  end

  defp cast_filter_value(value, :integer) when is_binary(value) do
    case Integer.parse(value) do
      {num, ""} -> num
      _ -> value
    end
  end

  defp cast_filter_value(value, _type), do: value

  # ── Private: Path Navigation ──

  defp get_in_path(nil, _path), do: nil
  defp get_in_path(data, []), do: data

  defp get_in_path(data, [key | rest]) when is_map(data) do
    # Support both string and atom keys
    value = Map.get(data, key) || Map.get(data, String.to_existing_atom(key))
    get_in_path(value, rest)
  rescue
    ArgumentError -> nil
  end

  defp get_in_path(_data, _path), do: nil
end
