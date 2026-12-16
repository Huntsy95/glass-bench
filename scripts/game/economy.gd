class_name Economy
## Pricing helpers for the shop economy. All dollar figures are game-balance
## ESTIMATES loosely based on typical hobby retail prices, not quotes.

## Sheet sizes in inches. ASSUMPTION: a glass entry's price_from_usd is the
## price of the smallest common size (SMALLEST_SIZE).
const SIZES := {"8x10": [8, 10], "12x12": [12, 12], "12x24": [12, 24], "24x24": [24, 24]}
const SMALLEST_SIZE := "8x10"
## Larger sheets are slightly cheaper per sq in (price ~ area^0.92). Estimate.
const SIZE_EXPONENT := 0.92

## Copper foil, USD per foot by width in inches (estimates; ~$7-10 per 36 yd roll).
const FOIL_COST_PER_FT := {0.1875: 0.07, 0.21875: 0.075, 0.25: 0.085, 0.3125: 0.10}
const DEFAULT_FOIL_WIDTH := 0.25
## Solder, USD per lb (estimate for 60/40 or lead-free) and usage per sq ft of panel (estimate).
const SOLDER_COST_PER_LB := 18.0
const SOLDER_LB_PER_SQFT := 0.12
## Flux, patina etc. flat per job (estimate).
const FLAT_SUPPLIES_USD := 1.5


static func size_area(size: String) -> float:
	var s: Array = SIZES.get(size, SIZES[SMALLEST_SIZE])
	return float(s[0]) * float(s[1])


## Price of one sheet of `glass` (a glass_library entry) at `size` key.
static func sheet_price(glass: Dictionary, size: String = SMALLEST_SIZE) -> float:
	var base: float = float(glass.get("price_from_usd", 0.0))
	var ratio := size_area(size) / size_area(SMALLEST_SIZE)
	return snappedf(base * pow(ratio, SIZE_EXPONENT), 0.01)


## Store price of one sheet after a discount fraction (0..MAX_DISCOUNT), e.g. the show dog's.
const MAX_DISCOUNT := 0.5
static func store_price(glass: Dictionary, size: String = SMALLEST_SIZE, discount := 0.0) -> float:
	return snappedf(sheet_price(glass, size) * (1.0 - clampf(discount, 0.0, MAX_DISCOUNT)), 0.01)


## Cheapest size key whose area is at least `area_sq_in`, or the largest.
static func size_for_area(area_sq_in: float) -> String:
	var best := ""
	for k in SIZES:
		if size_area(k) >= area_sq_in and (best == "" or size_area(k) < size_area(best)):
			best = k
	if best == "":
		for k in SIZES:
			if best == "" or size_area(k) > size_area(best):
				best = k
	return best


static func foil_cost_per_foot(width_in: float = DEFAULT_FOIL_WIDTH) -> float:
	var best_k := DEFAULT_FOIL_WIDTH
	var best_d := INF
	for k in FOIL_COST_PER_FT:
		if absf(float(k) - width_in) < best_d:
			best_d = absf(float(k) - width_in)
			best_k = k
	return FOIL_COST_PER_FT[best_k]


static func solder_cost(pounds: float) -> float:
	return pounds * SOLDER_COST_PER_LB


## Consumables for a job: foil from total piece perimeters (inches), solder
## from panel area (sq in). Returns {foil_ft, solder_lb, foil_cost, solder_cost, total}.
static func consumables(piece_perimeters_in: Array, panel_area_sq_in: float, foil_width_in: float = DEFAULT_FOIL_WIDTH) -> Dictionary:
	var perim := 0.0
	for p in piece_perimeters_in:
		perim += float(p)
	var foil_ft := perim / 12.0
	var lb := panel_area_sq_in / 144.0 * SOLDER_LB_PER_SQFT
	var fc := foil_ft * foil_cost_per_foot(foil_width_in)
	var sc := solder_cost(lb)
	return {"foil_ft": foil_ft, "solder_lb": lb, "foil_cost": fc, "solder_cost": sc,
		"total": snappedf(fc + sc + FLAT_SUPPLIES_USD, 0.01)}


static func job_profit(payout: float, glass_spent: float, consumables_cost: float) -> float:
	return payout - glass_spent - consumables_cost


## Rough glass cost implied by a panel area and waste percent: you must buy
## area / (1 - waste) of glass at the per-sq-in price of a size.
static func glass_cost_for(panel_area_sq_in: float, waste_pct: float, glass: Dictionary, size: String = "12x12") -> float:
	var needed := panel_area_sq_in / maxf(0.05, 1.0 - waste_pct / 100.0)
	var per_sq_in := sheet_price(glass, size) / size_area(size)
	return snappedf(needed * per_sq_in, 0.01)
