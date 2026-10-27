class_name VacationDays

#The vacation book's day rules: the day count, the start-day pass and the late call-off shift.
#Static helpers over one VacationBook; the book keeps the entry points.


#Each TAKEN row whose day before this one is a vacation day counts it for a living or hidden-dead merc;
#returns their uids.
static func count(book: VacationBook, day: int) -> Array[int]:
	var out: Array[int] = []
	for req: VacationRequest in book.rows:
		if req.state != VacationRequest.State.TAKEN or req.counted >= req.days:
			continue
		if day - 1 < req.start_day or day - 1 > req.end_day():
			continue
		if gone(GameState.merc_by_uid(req.merc_uid)):
			continue
		req.counted += 1
		out.append(req.merc_uid)
	return out


#Every live row of a merc that died or left the roster closes CANCELLED with no mail.
#A death the results screen has not told yet keeps the rows.
static func close_gone(book: VacationBook) -> void:
	for req: VacationRequest in book.rows:
		if req.is_live() and gone(GameState.merc_by_uid(req.merc_uid)):
			_drop(book, req)


#A PENDING row lapses on its start day; an APPROVED one starts, cancels when its merc is busy or Missing, or
#holds while the merc is queued.
static func start(book: VacationBook, day: int) -> void:
	for req: VacationRequest in book.rows:
		if req.start_day != day:
			continue
		if req.state == VacationRequest.State.PENDING:
			book.close(req, VacationRequest.State.REJECTED)
			continue
		if req.state != VacationRequest.State.APPROVED or GameState.is_queued(req.merc_uid):
			continue
		var merc: MercenaryData = GameState.merc_by_uid(req.merc_uid)
		if gone(merc):
			_drop(book, req)
		elif merc.missing_since >= 0 or not RestSystem.is_idle(merc):
			book.cancel(req)
		else:
			take(book, req, merc, day * CampaignClock.MINUTES_PER_DAY)


#The first day moves out by one; reaching the merc's next row merges with an APPROVED one inside the
#policy max, else trims a day. False when the trim leaves no day (CANCELLED, no mail).
static func shift_late(book: VacationBook, req: VacationRequest) -> bool:
	var next: VacationRequest = _next_row(book, req)
	var reaches: bool = next != null and next.start_day <= req.end_day() + 1
	req.start_day += 1
	if not reaches:
		return true
	if next.state == VacationRequest.State.APPROVED and req.days + next.days <= BenefitsManager.policy().max_len_days():
		req.days += next.days
		next.state = VacationRequest.State.MERGED
		return true
	req.days -= 1
	if req.days > 0:
		return true
	_drop(book, req)
	return false


#The merc's earliest PENDING or APPROVED row after req.
static func _next_row(book: VacationBook, req: VacationRequest) -> VacationRequest:
	var best: VacationRequest = null
	for other: VacationRequest in book.rows:
		if other == req or not other.is_open() or other.merc_uid != req.merc_uid or other.start_day <= req.start_day:
			continue
		if best == null or other.start_day < best.start_day:
			best = other
	return best


static func take(book: VacationBook, req: VacationRequest, merc: MercenaryData, from_minute: int) -> void:
	book.furlough_lines.append_array(RestSystem.vacation_start(merc, (req.end_day() + 1) * CampaignClock.MINUTES_PER_DAY,
		from_minute))
	req.state = VacationRequest.State.TAKEN
	book.changed.emit()


#A silent CANCELLED: no signal, so no mail.
static func _drop(book: VacationBook, req: VacationRequest) -> void:
	req.state = VacationRequest.State.CANCELLED
	book.changed.emit()


#A new row from a wish: PENDING with a reminder day and the requested signal, or APPROVED (auto) with approval OFF.
static func book_row(book: VacationBook, uid: int, start_day: int, days: int, today: int) -> void:
	var req: VacationRequest = VacationRequest.new()
	req.merc_uid = uid
	req.start_day = start_day
	req.days = days
	req.asked_day = today
	req.auto = not BenefitsManager.policy().approval
	req.state = VacationRequest.State.APPROVED if req.auto else VacationRequest.State.PENDING
	req.remind_day = -1 if req.auto else today + book.rng.randi_range(VacationBook.REMIND_MIN, VacationBook.REMIND_MAX)
	book.rows.append(req)
	if not req.auto:
		book.announce(req)
	book.changed.emit()


#Every merc the guild employs and that lives, captives included; the fired and the dead never count, though a death
#the results screen has not told yet still does.
static func employed() -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for merc: MercenaryData in GameState.mercs:
		if not gone(merc) and not BenefitsManager.fired.has(merc.merc_uid):
			out.append(merc)
	return out


#A merc no row may use: off the roster, or dead with the death already told.
static func gone(merc: MercenaryData) -> bool:
	return merc == null or (merc.is_dead and not GameState.hides_death(merc))
