class_name GuiDates

#Date and duration text for the GUI screens, over TrynnCalendar day indices. A day index counts
#whole days from minute 0, so every reading converts with CampaignClock.MINUTES_PER_DAY first.

const MONTH_LETTERS := 3


#"2 Daith 212" for a day index.
static func day_text(day_index: int) -> String:
	var date: Dictionary = TrynnCalendar.date_of(day_index * CampaignClock.MINUTES_PER_DAY)
	return "%d %s %d" % [int(date["day"]), str(date["month_name"]), int(date["year"])]


#"2 Dai": the same date without the year, the month cut to its first three letters.
static func short_text(day_index: int) -> String:
	var date: Dictionary = TrynnCalendar.date_of(day_index * CampaignClock.MINUTES_PER_DAY)
	return "%d %s" % [int(date["day"]), str(date["month_name"]).substr(0, MONTH_LETTERS)]


#The short date of a day index, then the clock time of an absolute minute.
static func day_time_text(day_index: int, minute: int) -> String:
	return "%s %s" % [short_text(day_index), TrynnCalendar.time_text(minute)]


#"1 Day", "3 Days": the count, then the word with an s unless the count is exactly one.
static func plural(n: int, word: String) -> String:
	return str(n) + " " + word + ("" if n == 1 else "s")


#"1 day", "12 days"; minus one reads singular as well.
static func days_text(n: int) -> String:
	return "%d day" % n if n == -1 else plural(n, "day")


#"Today", "1 Day From Now", "12 Days From Now".
static func from_now_text(n: int) -> String:
	return "Today" if n <= 0 else plural(n, "Day") + " From Now"


#"Today", "1 Day Ago", "3 Days Ago" for n days in the past.
static func ago_text(n: int) -> String:
	return "Today" if n <= 0 else plural(n, "Day") + " Ago"


#"Just now", "5 Minutes Ago", "2 Hours Ago", "3 Days Ago" for a count of minutes in the past.
static func minutes_ago_text(minutes: int) -> String:
	if minutes < 1:
		return "Just now"
	if minutes < 60:
		return plural(minutes, "Minute") + " Ago"
	var hours: int = floori(minutes / 60.0)
	if hours < 24:
		return plural(hours, "Hour") + " Ago"
	return ago_text(floori(hours / 24.0))


#minutes_ago_text of the time between a Unix time and the system clock.
static func since_unix_text(unix: int) -> String:
	return minutes_ago_text(floori((Time.get_unix_time_from_system() - unix) / 60.0))


#"Last save: Auto-save, 5 Minutes Ago" from a SaveIndex.last_save() value; "No save yet" for none.
static func last_save_line(last: Dictionary) -> String:
	if last.is_empty():
		return "No save yet"
	var age: String = since_unix_text(int(last.get("unix", 0)))
	var kind: String = str(last.get("kind", ""))
	return "Last save: " + (age if kind == "" else "%s, %s" % [kind, age])


#"2 Days, 5 Hours", "1 Day, 1 Hour" for a count of hours; a part hour is dropped and a count under zero
#reads as zero.
static func duration_text(hours: float) -> String:
	var whole: int = maxi(0, int(floor(hours)))
	return "%s, %s" % [plural(floori(float(whole) / 24.0), "Day"), plural(whole % 24, "Hour")]


#The delivery line of an order: past its arrival day it reads Delivered.
static func eta_text(days_left: int) -> String:
	if days_left < 0:
		return "Delivered"
	if days_left == 0:
		return "Arrives today"
	return "Arrives in %s" % days_text(days_left)
