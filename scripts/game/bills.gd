class_name Bills
## Rent, utilities, starting debt, late fees and soft eviction rule.
## Works on a ShopState or a Dictionary shop plus the business `extra` dict.
## SAVE: persist `extra` as top-level save section "business". Keys used by this module:
##   extra.bills: Array of open bills {id, kind, label, amount, due_day, late: bool, overdue_days}
##   extra.debt: float principal;  extra.debt_started: bool
##   extra.modifiers: Array {kind, value, until_day} (events can add rent_add)
## All numbers are game-balance ESTIMATES.

const RENT_PERIOD := 7
const UTIL_PERIOD := 14
const UTILITY_AMOUNT := 18.0
## Weekly rent by board tier (12x12 lap board .. big table).
const RENT_BY_TIER := [45.0, 70.0, 105.0, 160.0]
const START_DEBT := 400.0
const DEBT_WEEKLY_INTEREST := 0.05
const DEBT_MIN_PCT := 0.10
const DEBT_MIN_FLOOR := 20.0
const GRACE_DAYS := 2
const LATE_FEE_PCT := 0.10
const LATE_FEE_MIN := 5.0
const LATE_REP_PENALTY := 1
const WARN_OVERDUE_RENT := 1
const EVICT_OVERDUE_RENT := 3


static func new_extra(start_debt: float = 0.0) -> Dictionary:
	return {"bills": [], "debt": start_debt, "debt_started": start_debt > 0.0, "supplies": {},
		"pets": {}, "events_seen": {}, "modifiers": [], "pending_bills": 0}


static func rent_amount(shop: Variant, extra: Dictionary = {}) -> float:
	var t := clampi(Equipment.board_tier(shop), 0, RENT_BY_TIER.size() - 1)
	var r: float = RENT_BY_TIER[t]
	for m in extra.get("modifiers", []):
		if m.kind == "rent_add" and int(m.until_day) >= int(Equipment.sget(shop, "day", 1)):
			r += float(m.value)
	return r


static func debt_minimum(extra: Dictionary) -> float:
	var d := float(extra.get("debt", 0.0))
	if d <= 0.0:
		return 0.0
	return minf(d, maxf(DEBT_MIN_FLOOR, snappedf(d * DEBT_MIN_PCT, 0.01)))


static func _bill(kind: String, label: String, amount: float, day: int) -> Dictionary:
	return {"id": "%s-d%d" % [kind, day], "kind": kind, "label": label, "amount": snappedf(amount, 0.01),
		"due_day": day, "late": false, "overdue_days": 0}


## Bills that fall due exactly on `day` (pure; does not mutate).
static func due(shop: Variant, day: int, extra: Dictionary = {}) -> Array:
	var out: Array = []
	if day > 0 and day % RENT_PERIOD == 0:
		out.append(_bill("rent", "Weekly rent", rent_amount(shop, extra), day))
	if day > 0 and day % UTIL_PERIOD == 0:
		out.append(_bill("utilities", "Utilities", UTILITY_AMOUNT, day))
	if day > 0 and day % RENT_PERIOD == 0 and float(extra.get("debt", 0.0)) > 0.0:
		var interest := float(extra.debt) * DEBT_WEEKLY_INTEREST
		var principal_after := float(extra.debt) + interest
		var b := _bill("debt", "Loan payment", minf(principal_after, maxf(DEBT_MIN_FLOOR, principal_after * DEBT_MIN_PCT)), day)
		b["interest"] = snappedf(interest, 0.01)
		out.append(b)
	return out


## Call after the day advanced. Adds newly due bills to extra.bills (debt interest accrues
## then) and applies late fees / reputation hits. Returns {new:[], penalties:[]}.
static func tick(shop: Variant, extra: Dictionary) -> Dictionary:
	var day := int(Equipment.sget(shop, "day", 1))
	var new_bills := due(shop, day, extra)
	var open: Array = extra.get("bills", [])
	for b in new_bills:
		if b.kind == "debt":
			extra["debt"] = snappedf(float(extra.debt) + float(b.interest), 0.01)
		open.append(b)
	var pen: Array = []
	for b in open:
		b["overdue_days"] = maxi(0, day - int(b.due_day))
		if int(b.overdue_days) > GRACE_DAYS and not b.late:
			b["late"] = true
			b["late_fee"] = maxf(LATE_FEE_MIN, snappedf(float(b.amount) * LATE_FEE_PCT, 0.01))
			var fee := maxf(LATE_FEE_MIN, snappedf(float(b.amount) * LATE_FEE_PCT, 0.01))
			b["amount"] = snappedf(float(b.amount) + fee, 0.01)
			var rep := maxi(0, int(Equipment.sget(shop, "reputation", 0)) - LATE_REP_PENALTY)
			Equipment.sset(shop, "reputation", rep)
			pen.append({"bill": b.id, "fee": fee, "reputation": -LATE_REP_PENALTY})
	extra["bills"] = open
	return {"new": new_bills, "penalties": pen}


static func open_bills(extra: Dictionary) -> Array:
	return extra.get("bills", [])


static func total_owed(extra: Dictionary) -> float:
	var t := 0.0
	for b in open_bills(extra):
		t += float(b.amount)
	return t


## Pay a bill in full. Returns false if too poor or not open.
static func pay(shop: Variant, bill: Dictionary, extra: Dictionary) -> bool:
	var open := open_bills(extra)
	var idx := -1
	for i in open.size():
		if open[i].id == bill.get("id", ""):
			idx = i
	var amt := float(bill.get("amount", 0.0))
	if idx < 0 or float(Equipment.sget(shop, "money", 0.0)) < amt:
		return false
	Equipment.sset(shop, "money", float(Equipment.sget(shop, "money", 0.0)) - amt)
	var b: Dictionary = open[idx]
	if b.kind == "debt":
		# Interest was already added to principal at tick; payment reduces principal.
		extra["debt"] = maxf(0.0, snappedf(float(extra.get("debt", 0.0)) - amt + (float(b.get("late_fee", 0.0))), 0.01))
	open.remove_at(idx)
	return true


## Extra voluntary payment toward the loan.
static func pay_debt(shop: Variant, extra: Dictionary, amount: float) -> bool:
	var m := float(Equipment.sget(shop, "money", 0.0))
	var a := minf(amount, float(extra.get("debt", 0.0)))
	if a <= 0.0 or m < a:
		return false
	Equipment.sset(shop, "money", m - a)
	extra["debt"] = snappedf(float(extra.debt) - a, 0.01)
	return true


## "ok" | "warning" (overdue rent) | "final_notice" | "evicted" (soft game over; caller decides).
static func status(extra: Dictionary) -> String:
	var n := 0
	for b in open_bills(extra):
		if b.kind == "rent" and int(b.get("overdue_days", 0)) > GRACE_DAYS:
			n += 1
	if n >= EVICT_OVERDUE_RENT:
		return "evicted"
	if n == EVICT_OVERDUE_RENT - 1:
		return "final_notice"
	if n >= WARN_OVERDUE_RENT:
		return "warning"
	return "ok"
