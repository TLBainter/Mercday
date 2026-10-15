class_name GenRecord
#What the round reads from a record: overall, last month and blended success rates and the success streak.


#A null record reads as an empty one.
static func rates(record: GuildRecord, now: int) -> Dictionary:
	var source: GuildRecord = record if record != null else GuildRecord.new()
	return {
		"overall": source.overall(),
		"recent": source.recent(now),
		"blended": source.blended(now),
		"streak": source.streak,
	}
