extends Gauges
## Instruments that believe the tool is frozen, whether or not it is.
var cold := 0.0
var blows := 0.0

func frost(_p: Player, _tool: int) -> float:
	return cold

func smacking(_p: Player) -> float:
	return blows
