defmodule Bonfire.UI.Kanban do
  @moduledoc "./README.md" |> File.stream!() |> Enum.drop(1) |> Enum.join()
  use Bonfire.Common.Config
  use Bonfire.Common.Localise
  import Bonfire.Common.Modularity.DeclareHelpers

  declare_extension(l("Kanban"),
    icon: "ph:kanban-fill",
    emoji: "📋",
    description: l("Shows a group's task lists as boards, with columns of cards to drag.")
  )

  def repo, do: Bonfire.Common.Config.repo()
end
