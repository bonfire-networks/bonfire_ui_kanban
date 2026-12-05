defmodule Bonfire.UI.Kanban.ListBoardLive do
  @moduledoc """
  A divlab list shown as a board: its columns side by side, each with its tasks as cards (team-docs `plans/kanban-pure-view.md`). It's one of the layouts of divlab's list page (`Bonfire.Divlab.Web.ListPageLive.layouts/0`), registered in `Bonfire.UI.Kanban.RuntimeConfig`.

  A pure view: every read and write goes through `Bonfire.Divlab.Tasks` (`board/2`, `move/4`, `add_items/2`, `add_column/3`, `rename_column/4`, `move_column/4`), which checks boundaries and `:tag` on the list's group. Cards are divlab's `TaskRowLive`, so ticking, owners and opening the task's discussion work as on the list page; their events reload this board through `reload_module`. Dragging uses the shared `Draggable` hook (bonfire_ui_common): a card is dragged by its handle, and a refused move puts it back.
  """
  use Bonfire.UI.Common.Web, :stateful_component

  alias Bonfire.Divlab.Tasks
  alias Bonfire.Divlab.Web.TasksBoardLive

  prop list, :any, required: true

  # `[%{column: %{id, name, done?}, items: [task]}]`, from `Tasks.board/2`
  data columns, :list, default: []
  data members, :list, default: []
  data deletable, :any, default: MapSet.new()
  data may_edit, :boolean, default: false
  # the group's default audience for cards added here, as the list page picks it
  data boundary, :any, default: nil
  # bumped after each added card or column, so the add fields render empty again
  data added, :integer, default: 0
  data loaded_id, :any, default: nil
  # divlab's row actions reload this board (`Bonfire.Divlab.LiveHandler`'s `reload/1`)
  data reload_module, :atom, default: __MODULE__

  # the page passes its copy of `list` again on every re-render; once mounted, this board owns what it loaded
  def update(%{list: %{id: list_id}} = assigns, %{assigns: %{loaded_id: list_id}} = socket),
    do: {:ok, assign(socket, Map.delete(assigns, :list))}

  # a row's owner picker asks its parent to reload (`send_update(parent, %{})`)
  def update(assigns, %{assigns: %{loaded_id: loaded_id}} = socket)
      when not is_map_key(assigns, :list) and not is_nil(loaded_id),
      do: {:ok, socket |> assign(assigns) |> load()}

  def update(assigns, socket) do
    socket = assign(socket, assigns)
    list = socket.assigns.list
    context = socket.assigns[:__context__]
    group = load_group(list.context_id, context)

    {:ok,
     socket
     |> assign(
       loaded_id: list.id,
       reload_module: __MODULE__,
       members: TasksBoardLive.members(group, context),
       may_edit: Bonfire.Boundaries.can?(current_user(context), :tag, list.context_id) == true,
       boundary:
         group && group |> Bonfire.Classify.Boundaries.list_post_audiences() |> List.first()
     )
     |> load()}
  end

  @doc "Loads the board's columns and cards, with each card's owner and replies count, and which cards the current user may delete."
  def load(socket) do
    me = current_user(socket)

    case Tasks.board(id(socket.assigns.list), current_user: me) do
      {:ok, columns} ->
        items =
          columns
          |> Enum.flat_map(& &1.items)
          |> repo().maybe_preload(provider: [:profile, :character], replied: [])
          |> Map.new(&{&1.id, &1})

        assign(socket,
          columns: Enum.map(columns, fn c -> %{c | items: Enum.map(c.items, &items[&1.id])} end),
          deletable: Tasks.deletable(me, Map.values(items))
        )

      error ->
        error(error, "Could not load the board")
        assign(socket, columns: [])
    end
  end

  # a card dropped in a column (the `Draggable` hook's payload); a refused move is put back by the hook
  def handle_event(
        "move_card",
        %{"source_item" => task_id, "target_parent" => column_id, "new_index" => index},
        socket
      ) do
    case Tasks.move(task_id, column_id, index, current_user: current_user_required!(socket)) do
      {:ok, _} ->
        {:reply, %{}, load(socket)}

      error ->
        error(error, "Could not move the task")
        {:reply, %{refused: true}, assign_error(socket, l("Could not move the task"))}
    end
  end

  # a card written at the bottom of a column: an item of this list, then placed last in that column
  def handle_event("add_card", %{"column_id" => column_id, "text" => text}, socket) do
    me = current_user_required!(socket)
    list = socket.assigns.list

    with {:ok, items} <-
           Tasks.add_items(text,
             current_user: me,
             context_id: list.context_id,
             list_id: list.id,
             boundary: socket.assigns.boundary
           ),
         :ok <- place(items, column_id, me) do
      {:noreply, socket |> assign(added: socket.assigns.added + 1) |> load()}
    else
      error ->
        error(error, "Could not add the task")
        {:noreply, assign_error(socket, l("Could not add the task"))}
    end
  end

  def handle_event("add_column", %{"name" => name}, socket) do
    case String.trim(name) do
      "" ->
        {:noreply, socket}

      name ->
        socket.assigns.list
        |> id()
        |> Tasks.add_column(name, current_user: current_user_required!(socket))
        |> after_column_change(assign(socket, added: socket.assigns.added + 1))
    end
  end

  # the column's name, written in place: saved on blur, ignored when blank or unchanged
  def handle_event("rename_column", %{"column_id" => column_id, "value" => value}, socket) do
    name = String.trim(value || "")
    column = Enum.find_value(socket.assigns.columns, &(&1.column.id == column_id && &1.column))

    if name == "" or is_nil(column) or name == column.name do
      {:noreply, socket}
    else
      socket.assigns.list
      |> id()
      |> Tasks.rename_column(column_id, name, current_user: current_user_required!(socket))
      |> after_column_change(socket)
    end
  end

  # a column moved one place left or right, from its menu (no drag, so it works from the keyboard)
  def handle_event("move_column", %{"column_id" => column_id, "by" => by}, socket) do
    ids = Enum.map(socket.assigns.columns, & &1.column.id)
    from = Enum.find_index(ids, &(&1 == column_id))
    to = from && from + if(by == "-1", do: -1, else: 1)

    if is_nil(to) or to < 0 or to >= length(ids) do
      {:noreply, socket}
    else
      socket.assigns.list
      |> id()
      |> Tasks.move_column(column_id, to, current_user: current_user_required!(socket))
      |> after_column_change(socket)
    end
  end

  defp after_column_change({:ok, _}, socket), do: {:noreply, load(socket)}

  defp after_column_change(error, socket) do
    error(error, "Could not change the column")
    {:noreply, assign_error(socket, l("Could not change the column"))}
  end

  # each new card last in the column it was written in, stopping at the first error
  defp place(items, column_id, me) do
    Enum.reduce_while(items, :ok, fn item, :ok ->
      case Tasks.move(item.id, column_id, :last, current_user: me) do
        {:ok, _} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp load_group(nil, _context), do: nil

  defp load_group(group_id, context) do
    case Bonfire.Classify.Categories.get(group_id, [:default, current_user: current_user(context)]) do
      {:ok, group} -> group
      _ -> nil
    end
  end
end
