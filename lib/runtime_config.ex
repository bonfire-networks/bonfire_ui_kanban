defmodule Bonfire.UI.Kanban.RuntimeConfig do
  use Bonfire.Common.Localise

  @behaviour Bonfire.Common.ConfigModule
  def config_module, do: true

  @doc """
  Sets runtime configuration for the extension (typically by reading ENV variables).
  """
  def config do
    import Config

    # the board as a layout of divlab's list page, which reads this key (`Bonfire.Divlab.Web.ListPageLive.layouts/0`): divlab names no layout, kanban registers itself
    config :bonfire, :ui,
      task_list: [
        layouts: [
          board: %{
            module: Bonfire.UI.Kanban.ListBoardLive,
            label: l("Board"),
            icon: "ph:kanban"
          }
        ]
      ]
  end
end
