defmodule Bonfire.UI.Kanban.BoardVisibilityTest do
  @moduledoc """
  A board made with the "Create a board" form gets the maker's general default boundary, so with a public default another user sees it.
  """
  use Bonfire.UI.Kanban.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest, only: []
  import PhoenixTest

  alias Bonfire.Common.Settings

  test "a board made with a public default is visible to another user" do
    account = fake_account!()
    me = fake_user!(account)

    {:ok, _} =
      Settings.put([:bonfire_boundaries, :default_boundary_preset], :public,
        current_user: me,
        scope: :user
      )

    me = Bonfire.Common.Repo.maybe_preload(me, :settings, force: true)
    other_account = fake_account!()
    other = fake_user!(other_account)

    conn(user: me, account: account)
    |> visit("/kanban/my-workspaces")
    |> fill_in("Add a title", with: "Public board")
    |> click_button("Publish")

    board =
      Bonfire.Common.Config.repo().one!(
        from(p in ValueFlows.Process, where: p.name == "Public board")
      )

    assert Bonfire.Boundaries.can?(other, :read, board)

    conn(user: other, account: other_account)
    |> visit("/kanban/discover")
    |> assert_has("*", text: "Public board")

    conn(user: other, account: other_account)
    |> visit("/kanban/b/#{board.id}")
    |> assert_has("*", text: "Public board")
  end
end
