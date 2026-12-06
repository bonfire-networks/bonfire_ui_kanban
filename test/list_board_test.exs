defmodule Bonfire.UI.Kanban.ListBoardTest do
  @moduledoc """
  A divlab list shown as a board, from the Board switch on the list's page (team-docs `plans/kanban-pure-view.md`). Replaces the tests of the 2021 `/kanban` board, which is gone. The board's rules (who may move, which column) are tested in divlab's `Bonfire.Divlab.Tasks.BoardTest`; here only that the view shows them and passes moves on.
  """
  use Bonfire.UI.Kanban.ConnCase, async: false

  alias Bonfire.Divlab.Tasks

  setup do
    account = fake_account!()
    me = fake_user!(account)

    group =
      Bonfire.Classify.Simulate.fake_group!(me, %{
        visibility: "members:private",
        default_content_visibility: "members:private"
      })

    {:ok, _} = Tasks.set_enabled(group, true, current_user: me)

    {:ok, %{list: list, items: [write, archive]}} =
      Tasks.create_list(%{name: "Sprint 47"}, ["Write the note", "Archive the pad"],
        current_user: me,
        context_id: group.id,
        boundary: "members:private"
      )

    %{account: account, me: me, list: list, write: write, archive: archive}
  end

  test "the list page's Board switch shows the list as columns of cards",
       %{account: account, me: me, list: list} do
    conn(user: me, account: account)
    |> PhoenixTest.visit("/discussion/#{list.id}")
    |> PhoenixTest.click_button("[data-role=list_layouts] button", "Board")
    |> PhoenixTest.assert_has("[data-role=board_column]", text: "To do")
    |> PhoenixTest.assert_has("[data-role=board_column]", text: "Doing")
    |> PhoenixTest.assert_has("[data-role=board_column][data-done]", text: "Done")
    |> PhoenixTest.assert_has("[data-role=board_card]", text: "Write the note")
    |> PhoenixTest.assert_has("[data-role=board_card]", text: "Archive the pad")
  end

  test "a card dropped in a column moves there", %{
    account: account,
    me: me,
    list: list,
    write: write
  } do
    {:ok, columns} = Tasks.columns(list.id, current_user: me)
    doing = Enum.find(columns, &(&1.name == "Doing"))

    {:ok, view, _html} = live(conn(user: me, account: account), "/discussion/#{list.id}")
    view |> element("[data-role=list_layouts] button", "Board") |> render_click()

    view
    |> element("#board_column_#{doing.id}_cards")
    |> render_hook("move_card", %{
      "source_item" => write.id,
      "target_parent" => doing.id,
      "new_index" => 0
    })

    assert has_element?(
             view,
             "#board_column_#{doing.id} [data-role=board_card]",
             "Write the note"
           )
  end

  test "a visitor without a session can't move a card through the `/LiveHandler` route",
       %{me: me, list: list, write: write} do
    {:ok, columns} = Tasks.columns(list.id, current_user: me)
    doing = Enum.find(columns, &(&1.name == "Doing"))

    get(
      build_conn(),
      "/LiveHandler/Bonfire.UI.Kanban.ListBoardLive/move_card?" <>
        URI.encode_query(%{
          "source_item" => write.id,
          "target_parent" => doing.id,
          "new_index" => "0"
        })
    )

    {:ok, board} = Tasks.board(list.id, current_user: me)
    assert board |> Enum.find(&(&1.column.id == doing.id)) |> Map.get(:items) == []
  end
end
