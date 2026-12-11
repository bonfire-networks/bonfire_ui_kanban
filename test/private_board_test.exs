defmodule Bonfire.UI.Kanban.PrivateBoardTest do
  @moduledoc """
  A board (a process) made with no boundary is private: its creator sees it on the discover page and on its own page, and another user sees it on neither. A public board is seen by the other user.
  """
  use Bonfire.UI.Kanban.ConnCase, async: false

  import PhoenixTest
  import ValueFlows.Simulate, only: [fake_process!: 2]

  setup do
    account = fake_account!()
    me = fake_user!(account)
    other_account = fake_account!()
    other = fake_user!(other_account)

    {:ok, me: me, account: account, other: other, other_account: other_account}
  end

  defp board(me, name, boundaries),
    do: fake_process!(me, %{name: name, to_boundaries: boundaries})

  test "the creator sees their private board on the discover page and on its page (control)", %{
    me: me,
    account: account
  } do
    board = board(me, "Creators private board", nil)

    conn(user: me, account: account)
    |> visit("/kanban/discover")
    |> assert_has("*", text: "Creators private board")

    conn(user: me, account: account)
    |> visit("/kanban/b/#{board.id}")
    |> assert_has("*", text: "Creators private board")
  end

  test "another user sees a public board on the discover page and on its page (control)", %{
    me: me,
    other: other,
    other_account: other_account
  } do
    board = board(me, "Shared public board", "public")

    conn(user: other, account: other_account)
    |> visit("/kanban/discover")
    |> assert_has("*", text: "Shared public board")

    conn(user: other, account: other_account)
    |> visit("/kanban/b/#{board.id}")
    |> assert_has("*", text: "Shared public board")
  end

  test "another user does not see a private board on the discover page", %{
    me: me,
    other: other,
    other_account: other_account
  } do
    board(me, "Hidden private board", nil)

    conn(user: other, account: other_account)
    |> visit("/kanban/discover")
    |> refute_has("*", text: "Hidden private board")
  end

  # the page raises `Bonfire.Fail` `:unauthorized`, which a LiveView mount turns into a redirect to the error page
  test "another user is refused a private board's page", %{
    me: me,
    other: other,
    other_account: other_account
  } do
    board = board(me, "Hidden private board", nil)

    assert "/error/unauthorized" ==
             redirected_to(
               get(conn(user: other, account: other_account), "/kanban/b/#{board.id}")
             )
  end

  test "a board id that does not exist is refused the same way", %{
    other: other,
    other_account: other_account
  } do
    assert "/error/unauthorized" ==
             redirected_to(
               get(
                 conn(user: other, account: other_account),
                 "/kanban/b/#{Needle.UID.generate()}"
               )
             )
  end
end
