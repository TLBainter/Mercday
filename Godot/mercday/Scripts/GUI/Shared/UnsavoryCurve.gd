class_name UnsavoryCurve extends SliderCurve

#The contract Unsavory track: value = lo + (hi - lo) * ratio ^ EXPONENT.
#The start is slow, so the first half of the travel covers under a fifth of the range,
#and the curve turns aggressive toward 100, where most of the range sits in the last stretch.
#Snap and the arrow-key step stay linear on the value, one step at a time.

const EXPONENT: float = 2.5


func ratio_of(value: float, lo: float, hi: float) -> float:
	var span: float = hi - lo
	if span <= 0.0:
		return 0.0
	return pow(clampf((value - lo) / span, 0.0, 1.0), 1.0 / EXPONENT)


func value_of(ratio: float, lo: float, hi: float) -> float:
	return lo + (hi - lo) * pow(clampf(ratio, 0.0, 1.0), EXPONENT)
