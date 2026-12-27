class_name BountyBoardView
extends TownBuildingView

## The bounty board standing in the Sanctuary town (bounty-board spec
## 2026-12-26). It behaves like a town building (hover, focus, bounce) but never
## grows; its badge counts the finished bounties waiting to be collected. The
## Diorama opens the BountyPanel when it is pressed.
##
## Example:
##   var view := BountyBoardView.new()
##   view.setup(load(BountyBoardView.PLOT_PATH))
##   view.set_waiting(GBountyBoard.done_count())

const PLOT_PATH: String = "res://assets/data/bounties/bounty_board_plot.tres"
## The board's art is flat and pale next to the buildings' painting: weathered down to
## their wood and stone tones.
const WEATHERED: Color = Color(0.74, 0.65, 0.55)


func setup(res: SanctuaryBuildingResource) -> void:
	super(res)
	_art.self_modulate = WEATHERED
