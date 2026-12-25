class_name App
extends RefCounted

# ==============================================================
#  VORTX app state + i18n + money.
#
#  MONEY RULE: every amount is stored in ONE base currency (EGP)
#  and converted only for display. Nothing is stored per-currency,
#  so numbers cannot drift between screens.
# ==============================================================

const BASE := "EGP"


const COUNTRY_CURRENCY := {
	# full Arab world, each with its own currency
	"EG": "EGP", "SA": "SAR", "AE": "AED", "KW": "KWD", "QA": "QAR", "BH": "BHD",
	"OM": "OMR", "JO": "JOD", "LB": "LBP", "SY": "SYP", "IQ": "IQD", "PS": "ILS",
	"YE": "YER", "SD": "SDG", "LY": "LYD", "TN": "TND", "DZ": "DZD", "MA": "MAD",
	"MR": "MRU", "SO": "SOS", "DJ": "DJF", "KM": "KMF",
	# plus the other supported markets
	"TR": "TRY", "IN": "INR", "US": "USD", "CN": "CNY",
}

# Payout rails follow the COUNTRY, never the display currency.
# One lookup: add a country here when it gets a local rail; anything not
# listed falls back to the Binance USDT (BEP20) route.
# rail ids: "egypt" = the six Egyptian wallets, "bank" = local bank transfer
# (IBAN / account number + holder name), "binance" = USDT on BEP20.
# Everything not listed falls back to binance. One edit per country to move it.
const COUNTRY_RAIL := {
	"EG": "egypt",
	"SA": "bank", "AE": "bank", "KW": "bank", "QA": "bank", "BH": "bank",
	"OM": "bank", "JO": "bank", "MA": "bank", "TN": "bank", "DZ": "bank",
	"LY": "bank", "TR": "bank", "IN": "bank", "US": "bank", "CN": "bank",
	# no local rail I can stand behind yet -> USDT on BEP20
	"LB": "binance", "SY": "binance", "IQ": "binance", "PS": "binance",
	"YE": "binance", "SD": "binance", "MR": "binance", "SO": "binance",
	"DJ": "binance", "KM": "binance",
}

const COUNTRY_ORDER := ["EG", "SA", "AE", "KW", "QA", "BH", "OM", "JO", "LB", "SY",
	"IQ", "PS", "YE", "SD", "LY", "TN", "DZ", "MA", "MR", "SO", "DJ", "KM",
	"TR", "IN", "US", "CN", ""]

const COUNTRY_NAMES := {
	"ar": {"EG": "مصر", "SA": "السعودية", "AE": "الإمارات", "KW": "الكويت", "QA": "قطر",
		"BH": "البحرين", "OM": "عمان", "JO": "الأردن", "LB": "لبنان", "SY": "سوريا",
		"IQ": "العراق", "PS": "فلسطين", "YE": "اليمن", "SD": "السودان", "LY": "ليبيا",
		"TN": "تونس", "DZ": "الجزائر", "MA": "المغرب", "MR": "موريتانيا",
		"SO": "الصومال", "DJ": "جيبوتي", "KM": "جزر القمر", "TR": "تركيا",
		"IN": "الهند", "US": "أمريكا", "CN": "الصين", "": "دول أخرى"
},
	"en": {"EG": "Egypt", "SA": "Saudi Arabia", "AE": "UAE", "KW": "Kuwait", "QA": "Qatar",
		"BH": "Bahrain", "OM": "Oman", "JO": "Jordan", "LB": "Lebanon", "SY": "Syria",
		"IQ": "Iraq", "PS": "Palestine", "YE": "Yemen", "SD": "Sudan", "LY": "Libya",
		"TN": "Tunisia", "DZ": "Algeria", "MA": "Morocco", "MR": "Mauritania",
		"SO": "Somalia", "DJ": "Djibouti", "KM": "Comoros", "TR": "Turkey",
		"IN": "India", "US": "United States", "CN": "China", "": "Other countries"
},
}

const LANGS := ["ar", "en", "hi", "zh", "tr"]
const LANG_NAMES := {"ar": "العربية", "en": "English", "hi": "हिन्दी", "zh": "中文", "tr": "Türkçe"}

# ---- live state (all money in EGP base) ----
static var lang := "ar"
static var currency := "EGP"          # display currency only
static var country := "EG"            # payout country: decides the rail
static var gems := 8450                  # 100 gems = 1 EGP
static var coins := 1240.0               # 1 coin = 1 EGP
static var gold := 0                     # gold: not withdrawable, buys upgrades
# a withdrawal claim that is still open holds the balance. The lock itself lives
# in the database; these two fields only mirror what the server said.
static var hold_id := ""
static var hold_amount := 0.0
static var hold_kind := ""         # which claim it is, gems or coins
# THE WITHDRAWAL CONDITION, his rule. The ads that satisfy it are watched on the
# withdrawal page itself and pay nothing - not coins, not gems, and they do not
# touch the ad task or the daily ad counter. A day qualifies when thirty of those
# ads are watched on it, and a day with twenty-nine does not count at all.
# The number of qualifying days scales with the amount: 30 for every 500 EGP band,
# so under 500 needs 30, 500 to 1,000 needs 60, 1,000 to 1,500 needs 90.
const ACT_ADS_PER_DAY := 30
const ACT_BAND_EGP := 500.0
# he can switch the whole condition off and change the days per band from the
# config document, without a build. On unless the config says off: a config that
# failed to arrive must not turn a payout condition into no condition at all.
static var withdraw_condition := true
static var withdraw_days_per_band := 30
# the day the ad counter below belongs to, the ads watched on it, and the days
# that have qualified since the last claim. All three travel in the progress
# document, so a reinstall does not hand him a fresh 30 days.
static var act_day := ""
static var act_day_ads := 0
static var act_days := 0
# when the account last reported that a withdrawal was paid and the days were
# spent. It travels in the progress document so a device holding an old count
# cannot push it back after the account has moved on.
static var act_reset_at := 0.0
static var upgrades := {}                # owned upgrade ids
static var referral_code := ""
static var invites_done := 0          # no invite can be counted until codes live on the account
# seconds the app has been open today, for the "stay online 30 minutes" task.
# Kept in seconds so a minute boundary is never lost to rounding, and saved with
# the rest of the day's progress.
static var online_seconds := 0.0
static var online_day := ""
static var invites_goal := 3
static var rank := 12

# stars are the season currency: one per finished invite, one for the chest at
# the end of the daily bar. They are counted here and published to the board;
# the season freeze, not this number, is what pays.
static var chest_stars := 0
static var board_rows: Array = []
# the player's own withdrawal claims, read from the account and shown as a
# history in Settings. Read-only: nothing here can make or change a claim.
static var claims: Array = []
# the player's invites: one row per person who used his link or code.
# status "pending" pays nothing and counts for nothing until the invited player
# finishes that day's tasks; "counted" is the only state that pays or ranks.
static var referrals: Array = []
# a code that arrived in a link before there was an account. It is kept on the
# device until the player signs in, and then attached once.
static var pending_invite_code := ""
static var welcome_paid := false
# an invite that has been typed but not yet attached. The code is kept and the
# attach is retried on every app open until it lands or a week has passed: the
# common launch case is a friend who signs up before the inviter's device has
# ever published a code, and that must not cost the invite for ever.
static var invite_code_at := 0.0
static var invite_attached := false
const INVITE_RETRY_DAYS := 7

static func invite_retry_due() -> bool:
	if pending_invite_code == "" or invite_attached:
		return false
	if invite_code_at <= 0.0:
		return true
	return (Time.get_unix_time_from_system() - invite_code_at) < INVITE_RETRY_DAYS * 86400.0

static func invite_save_code(code: String) -> void:
	var c := code.strip_edges().to_upper()
	if c == "" or c == pending_invite_code:
		return
	pending_invite_code = c
	invite_code_at = Time.get_unix_time_from_system()
	invite_attached = false
	save_prefs()

static func invites_counted() -> int:
	var n := 0
	for r in referrals:
		if r is Dictionary and str(r.get("status", "")) == "counted":
			n += 1
	return n

static func invites_pending() -> int:
	var n := 0
	for r in referrals:
		if r is Dictionary and str(r.get("status", "")) == "pending":
			n += 1
	return n

static func stars_now() -> int:
	return maxi(0, invites_done) + chest_stars
static var tasks_pct := 45
static var one_time_50_used := false
# the ads task is wired to a real counter: it starts where the design frame had
# it and only ever moves when an ad surface closes
static var ads_watched := 0            # real counter, starts empty
static var ad_watches := 0             # placements watched, for the first-ten rule
static var ads_task_paid := false
# one-time-only tasks: a task finished today shows as done; a task finished on an
# earlier day is retired and never appears again
static var cloud_uid := ""
static var cloud_email := ""
static var channel_url := ""       # from config/app in the database
static var download_url := ""      # where the official build lives, from config
# every sha-256 this build is allowed to be signed with, from config/build.json.
# A LIST, not one value: his own keystore signs the builds he installs himself,
# and Play re-signs the same app with Google's key, so both have to be accepted
# or every honest Play user would be told he is running a fake. Empty list means
# the check is off, which is what a dev build wants and the log says out loud.
static var SIG_HASHES: Array = []
static var maintenance := false    # whole-game halt, from config/app
static var maintenance_msg := ""

# ---- connectivity and the credit queue ----
# net is what the last probe saw. pending holds every credit the server has not
# confirmed yet. The receipt name is written at the moment the event happens and
# never at the moment it is sent, so a credit that waits for a connection and one
# that lands straight away are the same receipt and the server can tell them apart.
static var net := true
static var pending: Array = []
static var chest_claimed := {}      # local cache; the receipt on the server is the guard
static var task_day := ""
static var task_done := {}
static var task_retired := []

# His four categories, one concrete upgrade each, priced in gold. The effect is
# applied in the run, not just displayed. "vehicles" has no vehicle in the run
# yet, so it is listed and marked rather than faked.
const UPGRADES := [
	{"id": "weapons", "cat": "cat_weapons", "icon": "fire", "price": 150, "name": "upg_weapons",
	 "effect": "upg_weapons_e", "fire": 2.0, "dmg": 0.0, "rev": 0.0, "squad": 0},
	{"id": "power", "cat": "cat_power", "icon": "bolt", "price": 250, "name": "upg_power",
	 "effect": "upg_power_e", "fire": 0.0, "dmg": 15.0, "rev": 0.0, "squad": 0},
	{"id": "squad", "cat": "cat_squad", "icon": "flag", "price": 350, "name": "upg_squad",
	 "effect": "upg_squad_e", "fire": 0.0, "dmg": 0.0, "rev": 0.0, "squad": 1},
	{"id": "vehicles", "cat": "cat_vehicles", "icon": "cart", "price": 1000, "name": "upg_vehicles",
	 "effect": "upg_vehicles_e", "fire": 0.0, "dmg": 0.0, "rev": 0.0, "squad": 0},
]

static func owns(id: String) -> bool:
	return upgrades.has(id) and bool(upgrades[id])

static func upgrade_bonus(key: String) -> float:
	var total := 0.0
	for u in UPGRADES:
		if owns(str(u["id"])):
			total += float(u[key])
	return total

# watching one of the game's own ad placements pays coins: the first ten pay
# the maximum, after that a whole number between the two bounds. No halves.
const AD_COIN_MAX := 6
const AD_COIN_MIN := 3
const AD_COIN_FREE := 10

# His decision: 2,000 gems to the pound and 1,000 coins to the pound. Every reward
# amount stays exactly as it was - 10 a task, 100 a chest, 500 for invites, 20 for
# the video cards - because the point of moving the peg was to leave them alone.
const GEMS_PER_EGP := 2000
const COINS_PER_EGP := 1000
# The two referral numbers, and the only place either is written. His decision:
# 500 to the inviter when the invited player finishes that day's tasks, 50 to the
# invited player as a welcome on their first sign-up.
# The host the invite pages are served from - the Cloudflare Pages host once it is
# live. This is the ONLY place a host is written: every link the app produces
# follows it, and nothing else in the app names one.
# Every size in the app was authored at the old scale and is multiplied here, so
# the whole type hierarchy grows together instead of drifting screen by screen.
const TYPE_SCALE := 1.45

static func ts(v: float) -> int:
	return int(round(v * TYPE_SCALE))

const INVITE_HOST := "https://playvortx.pages.dev"

const PER_INVITE_REWARD := 500      # gems to the inviter, once the invite counts
const INVITE_WELCOME := 50          # gems to the invited player at sign-up
const INVITE_BONUS := 500           # gems at 3 invites
const TOTAL_LEVELS := 2000          # demo: he plans 2,000-3,000+
const GEMS_FLOOR_EGP := 6.0         # Egyptian route floor (12,000 gems at this peg)
const COINS_FLOOR_EGP := GEMS_FLOOR_EGP  # his call: the coin floor is the gem floor

const GEMS_FLOOR_USD := 1.0         # Binance route floor, in USD

static func gems_egp() -> float:
	return float(gems) / float(GEMS_PER_EGP)

static func coins_egp() -> float:
	return coins / float(COINS_PER_EGP)


# what a given coin count is worth, for a tier that is not the live balance
static func coins_egp_for(coins_amount: float) -> float:
	return coins_amount / float(COINS_PER_EGP)

static func user_name() -> String:
	return "يوسف محمد" if lang == "ar" else "Youssef Mohammed"

static func rail_for(cc: String) -> String:
	return str(COUNTRY_RAIL.get(cc, "binance"))

static func country_name(cc: String) -> String:
	var table: Dictionary = COUNTRY_NAMES.get(lang, COUNTRY_NAMES["en"])
	if table.has(cc):
		return table[cc]
	return str(COUNTRY_NAMES["en"].get(cc, cc))

static func is_rtl() -> bool:
	return lang == "ar"

# ---------- money formatting ----------
static func to_display(egp: float) -> float:
	return Rates.convert(egp, currency)

static func fmt(egp: float) -> String:
	var v: float = to_display(egp)
	var decimals: int = 0
	if not is_equal_approx(v, round(v)):
		decimals = 2 if absf(v) >= 0.01 else 3
	return "%s %s" % [_group(v, decimals), currency]

# plain count, no currency code (coin counts)
static func count(n: float) -> String:
	return _group(n, 0)

static func _group(v: float, decimals: int) -> String:
	var neg := v < 0.0
	v = absf(v)
	var scale := pow(10.0, decimals)
	var total := int(round(v * scale))
	var whole := total / int(scale)
	var frac := total % int(scale)
	var s := str(whole)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	if decimals > 0:
		out += "." + ("%0*d" % [decimals, frac])
	return ("-" if neg else "") + out

static func int_gems() -> String:
	return _group(float(gems), 0)

# ---------- prefs ----------
# the value the build was signed with, read from the project, not from the
# network: a check against a server value would only prove the server answered
static func load_build() -> void:
	SIG_HASHES = []
	var f := FileAccess.open("res://config/build.json", FileAccess.READ)
	if f == null:
		push_warning("signature check OFF: config/build.json is missing")
		print("SIGCHECK off: config/build.json is missing")
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		push_warning("signature check OFF: config/build.json is not readable JSON")
		print("SIGCHECK off: config/build.json is not readable JSON")
		return
	var raw: Variant = (parsed as Dictionary).get("sig_sha256", [])
	var items: Array = raw if raw is Array else [raw]
	for it in items:
		var h := str(it).strip_edges().to_lower().replace(":", "")
		if h != "":
			SIG_HASHES.append(h)
	if SIG_HASHES.is_empty():
		push_warning("signature check OFF: config/build.json lists no certificate hashes")
		print("SIGCHECK off: no certificate hashes in config/build.json")
	else:
		print("SIGCHECK on: %d accepted certificate hash(es)" % SIG_HASHES.size())


static func load_prefs() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://vortx.cfg") == OK:
		var l := str(cf.get_value("app", "lang", ""))
		var c := str(cf.get_value("app", "currency", ""))
		var k := str(cf.get_value("app", "country", "EG"))
		if LANGS.has(l):
			lang = l
		if Rates.CURRENCIES.has(c):
			currency = c
		if COUNTRY_ORDER.has(k):
			country = k
		coins = float(cf.get_value("app", "coins", coins))
		gems = int(cf.get_value("app", "gems", gems))
		gold = int(cf.get_value("app", "gold", gold))
		var up = cf.get_value("app", "upgrades", {})
		if up is Dictionary:
			upgrades = up
		ads_watched = int(cf.get_value("app", "ads_watched", ads_watched))
		ad_watches = int(cf.get_value("app", "ad_watches", ad_watches))
		ads_task_paid = bool(cf.get_value("app", "ads_task_paid", ads_task_paid))
		cloud_uid = str(cf.get_value("app", "cloud_uid", cloud_uid))
		cloud_email = str(cf.get_value("app", "cloud_email", cloud_email))
		var cc = cf.get_value("app", "chest_claimed", {})
		if cc is Dictionary:
			chest_claimed = cc
		task_day = str(cf.get_value("app", "task_day", task_day))
		var td = cf.get_value("app", "task_done", {})
		if td is Dictionary:
			task_done = td
		var tr = cf.get_value("app", "task_retired", [])
		if tr is Array:
			task_retired = tr
		var pd = JSON.parse_string(str(cf.get_value("app", "pending", "[]")))
		if pd is Array:
			pending = pd
		chest_stars = int(cf.get_value("app", "chest_stars", chest_stars))
		season_id = str(cf.get_value("app", "season_id", season_id))
		season_end = float(cf.get_value("app", "season_end", season_end))
		var pt = JSON.parse_string(str(cf.get_value("app", "prize_table", "[]")))
		if pt is Array:
			prize_table = pt

# ---- the clock ----
# The phone's clock is a number the player can set, and the day key decides when
# a daily task resets and when a season ends. The offset below is measured
# against the Date header of the connectivity probe; every day key and every
# season deadline is read through now_unix(). Offline the device clock is all
# there is, and the app says so rather than pretending.
static var clock_offset := 0.0
static var clock_synced := false

# ---- the season, from config/app ----
static var season_id := ""
static var season_end := 0.0          # unix seconds; 0 means config has no clock
static var prize_table: Array = []    # EGP per rank, index 0 is rank 1
static var prize_pool_declared := 0.0 # the pool the table must add up to

# THE RULE THAT MATTERS: a table that does not add up to the pool is not paid.
# The app only displays, so here it falls back to the declared pool and shows no
# per-rank amount. The settlement must go further and refuse to write anything,
# because a wrong split pays the wrong people real money.
static func prize_table_ok() -> bool:
	if prize_table.is_empty() or prize_pool_declared <= 0.0:
		return false
	var total := 0.0
	for v in prize_table:
		total += float(v)
	return absf(total - prize_pool_declared) < 0.01

static func now_unix() -> float:
	return Time.get_unix_time_from_system() + clock_offset

static func sync_clock(server_unix: float) -> void:
	if server_unix <= 0.0:
		return
	clock_offset = server_unix - Time.get_unix_time_from_system()
	clock_synced = true

static func today_key() -> String:
	if not clock_synced:
		return Time.get_date_string_from_system()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(int(now_unix()) + bias).substr(0, 10)

static func season_left_secs() -> int:
	if season_end <= 0.0:
		return -1
	return maxi(0, int(season_end - now_unix()))

# A count and its noun have to agree. Arabic has a singular, a dual and two
# plurals (3 to 10, and 11 and up), English has two forms, Turkish and Chinese
# take no plural after a numeral, and Hindi changes only the hour word. One
# word for every count reads as broken to a native speaker: "11 يوم" is wrong.
const AR_UNITS := {
	"d": ["يوم", "يومان", "أيام", "يوم"],
	"h": ["ساعة", "ساعتان", "ساعات", "ساعة"],
	"m": ["دقيقة", "دقيقتان", "دقائق", "دقيقة"],
}
const EN_UNITS := {
	"d": ["day", "days"],
	"h": ["hour", "hours"],
	"m": ["minute", "minutes"],
}

static func unit_word(n: int, kind: String) -> String:
	if lang == "ar":
		var f: Array = AR_UNITS.get(kind, AR_UNITS["d"])
		if n == 1:
			return f[0]
		# the dual carries its own number: "يومان", never "2 يومان"
		if n == 2:
			return f[1]
		if n >= 3 and n <= 10:
			return f[2]
		return f[3]
	if lang == "en":
		var e: Array = EN_UNITS.get(kind, EN_UNITS["d"])
		return e[0] if n == 1 else e[1]
	if lang == "hi" and kind == "h":
		return "घंटा" if n == 1 else "घंटे"
	return t("unit_" + kind)

# the number and its noun together, with the dual left bare
static func count_unit(n: int, kind: String) -> String:
	if lang == "ar" and n == 2:
		return unit_word(n, kind)
	return "%d %s" % [n, unit_word(n, kind)]

# "3d 4h" in the player's language, coarse on purpose: a season does not need
# seconds and a number that ticks invites people to watch it
static func season_left_text() -> String:
	var left := season_left_secs()
	if left < 0:
		return ""
	var d := left / 86400
	var h := (left % 86400) / 3600
	if d > 0:
		return "%s %s" % [count_unit(d, "d"), count_unit(h, "h")]
	return "%s %s" % [count_unit(h, "h"), count_unit((left % 3600) / 60, "m")]

static func prize_for(rank: int) -> float:
	if rank < 1 or prize_table.size() < rank or not prize_table_ok():
		return 0.0
	return float(prize_table[rank - 1])

static func prize_pool() -> float:
	if prize_table_ok():
		return prize_pool_declared
	if prize_pool_declared > 0.0:
		return prize_pool_declared
	return 10000.0

# Called when the tasks screen is built: the first build of a new day retires
# whatever was finished on an earlier day and starts today's counters at zero.
static func tasks_roll() -> void:
	var today := today_key()
	if task_day == today:
		return
	# the clock is corrected against the server once the connection answers, and
	# a correction that moves the day backwards must not wipe the day's work
	if task_day != "" and today < task_day:
		task_day = today
		save_prefs()
		return
	for id in task_done.keys():
		if not task_retired.has(id):
			task_retired.append(id)
	task_done.clear()
	task_day = today
	ads_watched = 0
	ads_task_paid = false

static func task_state(id: String) -> String:
	if task_retired.has(id):
		return "retired"
	if task_done.has(id):
		return "done"
	return "open"

# one second of the app being open. The counter belongs to today: a new day
# starts it again, because the task resets daily.
static func online_tick(seconds: float) -> void:
	var today := today_key()
	if online_day != today:
		online_day = today
		online_seconds = 0.0
	online_seconds += seconds


static func online_minutes() -> int:
	return int(online_seconds / 60.0)


static func task_finish(id: String) -> void:
	task_done[id] = true

# the link an invite travels as. It carries the code, so one tap is enough: the
# app reads the code out of it at sign-up and attaches the invite itself.
static func invite_link() -> String:
	var base := INVITE_HOST.strip_edges()
	if base == "":
		# the download URL from config/app is the only other place a host can come
		# from; there is no hard-coded host anywhere in the app
		base = download_url.strip_edges()
	if base == "":
		return ""
	base = base.trim_suffix("/")
	# the name rides along so the invite page can say who invited you; the page
	# falls back to a generic line when it is absent
	return "%s/i/%s?n=%s" % [base, referral_code_get(), user_name().uri_encode()]


static func referral_code_get() -> String:
	if referral_code != "":
		return referral_code
	var cf := ConfigFile.new()
	if cf.load("user://vortx.cfg") == OK:
		referral_code = str(cf.get_value("app", "referral_code", ""))
	if referral_code == "":
		referral_code = _make_code()
		var c2 := ConfigFile.new()
		c2.load("user://vortx.cfg")
		c2.set_value("app", "referral_code", referral_code)
		c2.save("user://vortx.cfg")
	return referral_code


static func _make_code() -> String:
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out := "EGS-"
	for i in range(4):
		out += chars[rng.randi_range(0, chars.length() - 1)]
	return out


static func save_prefs() -> void:
	var cf := ConfigFile.new()
	cf.load("user://vortx.cfg")
	cf.set_value("app", "lang", lang)
	cf.set_value("app", "currency", currency)
	cf.set_value("app", "country", country)
	cf.set_value("app", "coins", coins)
	cf.set_value("app", "gems", gems)
	cf.set_value("app", "gold", gold)
	cf.set_value("app", "upgrades", upgrades)
	cf.set_value("app", "ads_watched", ads_watched)
	cf.set_value("app", "ad_watches", ad_watches)
	cf.set_value("app", "ads_task_paid", ads_task_paid)
	cf.set_value("app", "cloud_uid", cloud_uid)
	cf.set_value("app", "cloud_email", cloud_email)
	cf.set_value("app", "chest_claimed", chest_claimed)
	cf.set_value("app", "task_day", task_day)
	cf.set_value("app", "task_done", task_done)
	cf.set_value("app", "task_retired", task_retired)
	cf.set_value("app", "pending", JSON.stringify(pending))
	cf.set_value("app", "chest_stars", chest_stars)
	cf.set_value("app", "season_id", season_id)
	cf.set_value("app", "season_end", season_end)
	cf.set_value("app", "prize_table", JSON.stringify(prize_table))
	cf.save("user://vortx.cfg")

# default to the phone's own language and currency
# what the game writes to game/<uid>: only what the app itself owns
static func cloud_state() -> String:
	return JSON.stringify({
		"gems": gems,
		"coins": coins,
		"gold": gold,
		"upgrades": upgrades,
		"rank": rank,
		"invites_done": invites_done,
		"lang": lang,
		"currency": currency,
		"country": country,
		"task_day": task_day,
		"task_done": task_done,
		"saved_at": Time.get_datetime_string_from_system(true),
	})

# set by main: how anything outside the app shell (the run scene) pays the
# account. Returns false when there is no signed-in session, and the caller
# then falls back to the local cache.
static var cloud_pay: Callable = Callable()
# set by main: writes the progress document. Used when a day qualifies, which is
# the only moment the withdrawal counter changes without a claim.
static var progress_push: Callable = Callable()

# gold is paid for kills, at the end of a run
const GOLD_PER_KILL := 1

static func gold_for_kills(kills: int) -> int:
	return maxi(0, kills) * GOLD_PER_KILL


# one ad placement watched: coins, through the account when signed in
static func ad_watch_paid(placement: String) -> int:
	ad_watches += 1
	var amt := AD_COIN_MAX
	if ad_watches > AD_COIN_FREE:
		amt = randi_range(AD_COIN_MIN, AD_COIN_MAX)
	var slot := "ad%d" % ad_watches
	if not pay_cloud(0, float(amt), 0, slot):
		coins += float(amt)
	save_prefs()
	return amt

static func pay_cloud(gems: int, coins: float, gold_amt: int, slot: String) -> bool:
	if not cloud_pay.is_valid():
		return false
	return bool(cloud_pay.call(gems, coins, gold_amt, slot))

# Every credit goes through the queue, online or not, so there is one place that
# decides when a receipt is written and one place that decides when it is sent.
static func queue_credit(gems: int, coins: float, gold_amt: int, rid: String, label: String) -> void:
	for e in pending:
		if str(e.get("rid", "")) == rid:
			return
	pending.append({
		"rid": rid,
		"gems": gems,
		"coins": coins,
		"gold": gold_amt,
		"label": label,
		"at": Time.get_datetime_string_from_system(true),
		"waited": not net,
	})
	save_prefs()

static func phone_defaults() -> void:
	var loc := OS.get_locale()
	var parts := loc.split("_")
	var l: String = parts[0].to_lower() if parts.size() > 0 else "en"
	var cc: String = parts[1].to_upper() if parts.size() > 1 else ""
	lang = l if LANGS.has(l) else "en"
	country = cc if COUNTRY_ORDER.has(cc) else ""
	if COUNTRY_CURRENCY.has(cc):
		currency = COUNTRY_CURRENCY[cc]
	elif l == "hi":
		currency = "INR"
	elif l == "ar":
		currency = "EGP"
	elif l == "zh":
		currency = "CNY"
	else:
		currency = "USD"

# ---------- strings ----------
static var S := {
"ar": {
	"addr_placeholder": "اكتب عنوان محفظتك",
	"addr_invalid": "العنوان مش صح — لازم يبدأ بـ 0x ويكون 42 حرف",
	"request_ok": "تم إرسال الطلب. هيتحول له من الإدارة",
	"roster_title": "المقاتلون",
	"roster_note": "اختار مقاتلك. الأرقام بتغيّر قوة الحركات وسرعتها.",
	"fight_start": "ابدأ القتال",
	"stat_pow": "القوة",
	"stat_speed": "السرعة",
	"stat_guard": "الدفاع",
	"fighter_mage": "كيسا",
	"fighter_rogue": "فيكس",
	"fighter_hooded": "شايد",
	"role_balanced": "متوازن",
	"role_bruiser": "مقاتل قوي",
	"role_zoning": "بعيد المدى",
	"role_rush": "سريع الهجوم",
	"role_counter": "مرتدّ",
	"tagline": "العب · اجمع · اسحب",
	"create_account": "أنشئ حسابك",
	"signin_sub": "بدون كلمة سر وبدون تسجيل دخول. حساب واحد لكل شخص، مربوط بحساب جوجل وجهازك.",
	"google_btn": "المتابعة بحساب جوجل",
	"signing_in": "جارٍ تسجيل الدخول…",
	"signed_in_as": "تم تسجيل الدخول باسم",
	"player_id": "معرّف اللاعب",
	"terms": "بالدخول أنت موافق على الشروط وسياسة الخصوصية.",
	"one_account_title": "حساب واحد لكل شخص",
	"account_title": "الحساب",
	"maint_title": "اللعبة تحت الصيانة",
	"maint_body": "بنصلّح حاجة وبنرجع حالاً. جرّب تاني بعد شوية.",
	"maint_retry": "حاول تاني",
	"net_title": "مفيش اتصال بالنت",
	"net_body": "اللعب شغال عادي. أي مكافأة بتتحفظ هنا وبتتبعت لوحدها أول ما النت يرجع.",
	"net_pending": "مستنية النت",
	"net_none": "مفيش حاجة مستنية — كله متبعت.",
	"net_retry": "جرّب تاني",
	"net_still_off": "لسه مفيش اتصال",
	"net_sent": "النت رجع — بيتبعت اللي مستني",
	"net_strip": "مفيش اتصال — %d مستنية",
	"net_landed": "المكافأة وصلت",
	"net_spend_refused": "مفيش نت — الشراء مرفوض. جرّب لما النت يرجع.",
	"net_last_balance": "الرصيد اللي شايفه آخر رقم وصل من السيرفر.",
	"earn_ad": "مكافأة إعلان",
	"earn_chest": "صندوق البروجرس",
	"earn_task": "مكافأة مهمة",
	"earn_run": "مكافأة الجولة",
	"earn_other": "مكافأة",
	"upg_short": "ناقص %d ذهب",
	"task_unavailable": "الفيديوهات مش متاحة لسه",
	"task_soon": "لسه",
	"upgrades_title": "الترقيات",
	"sort_level": "المستوى %d",
	"sort_score": "النقاط",
	"sort_win": "كمّلت المستوى!",
	"sort_lose": "الرف اتملى",
	"sort_next": "المستوى اللي بعده",
	"sort_again": "حاول تاني",
	"sort_home": "الرئيسية",
	"cat_weapons": "الأسلحة",
	"cat_power": "القوة",
	"cat_squad": "عدد الجنود",
	"cat_vehicles": "العربيات",
	"upg_weapons": "سلاح أسرع",
	"upg_weapons_e": "نيران أسرع: +2 طلقة في الثانية",
	"upg_power": "قوة النيران",
	"upg_power_e": "ضرر أعلى: +15 لكل طلقة",
	"upg_squad": "جندي زيادة",
	"upg_squad_e": "جندي إضافي في الطابور من أول الجولة",
	"upg_vehicles": "عربية",
	"upg_vehicles_e": "عربية مدرعة في الرتل، وبتفضل معاك في كل جولة",
	"hud_boss": "الزعيم",
	"hud_fire": "معدل النار",
	"hud_dmg": "الضرر",
	"hud_rev": "الإيراد",
	"hud_upgrade": "تطوير",
	"hud_clear": "المستوى خلص",
	"hud_collect": "اجمع",
	"hud_paused": "متوقف",
	"hud_resume": "كمل",
	"hud_lost": "خسرت الرتل",
	"log_gems_title": "سجل استخراج الجواهر",
	"log_coins_title": "سجل استخراج العملات الخضراء",
	"log_section": "سجل الاستخراج",
	"log_empty": "مفيش استخراج لسه",
	"log_pending": "قيد المراجعة",
	"log_paid": "اتدفع",
	"log_declined": "مرفوض",
	"log_receipt": "الإيصال",
	"log_worth": "بقيمة",
	"hud_end_coins": "%s عملة خضراء",
	"hud_end_kills": "%d قتيل",
	"run_giant": "عملاق",
	"run_stage": "المرحلة %d / %d",
	"ad_title": "إعلان",
	"ad_stand_body": "الإعلان الحقيقي بيفتح على الموبايل جوه صفحة الإعلان. الشاشة دي مكانه بس.",
	"ad_stand_tag": "المكان: %s",
	"upg_note": "الذهب من قتل الأعداء في اللعب. الأسعار والاختيارات دي مقترحي، مش تصميمك.",
	"upg_owned": "مفتوحة",
	"upg_buy": "شراء",
	"gold_unit": "ذهب",
	"not_signed_in": "مش مسجل الدخول",
	"sign_out": "تسجيل الخروج",
	"one_account_body": "لو حذفت اللعبة ورجعت نزّلتها، بتفتح على نفس الحساب ونفس الرصيد.",
	"hero_title": "جائزة تصنيف الأسبوع",
	"hero_sub": "للمركز الأول. التصنيف بيتجدد كل 7 أيام والجوائز بتتوزع على أول 100.",
	"hero_sub_live": "للمركز الأول. الجوائز بتتوزع على أول 100 لما الموسم يخلص.",
	"home_preview": "معاينة — التصنيف والجوائز لسه من غير سيرفر",
	"greeting": "أهلاً ",
	"start_play": "ابدأ اللعب",
	"tasks": "المهام",
	"referrals": "الإحالات",
	"levels": "المستويات",
	"leaderboard": "التصنيف",
	"settings": "الإعدادات",
	"tasks_title": "المهام",
	"tasks_sub": "تتجدد كل يوم بعد 12 بالليل",
	"progress_title": "شريط التقدم",
	"progress_note": "كل ما توصل 25 أو 50 أو 75 أو 100 بتاخد 100 جوهرة.",
	"today_tasks": "مهام اليوم",
	"start": "ابدأ",
	"claim": "استلم",
	"time_left": "الوقت الباقي",
	"done": "خلصت",
	"task_ads": "مشاهدة 10 إعلانات",
	"task_levels": "إكمال 15 مستوى",
	"task_videos20": "شاهد 20 فيديو",
	"task_online": "البقاء متصلاً 30 دقيقة",
	"task_invite": "دعوة 3 أشخاص",
	"task_videos": "مشاهدة 15 فيديو",
	"task_whatsapp": "الاشتراك في قناة واتساب",
	"minutes": "دقيقة",
	"one_time_note": "المهام تُعمل مرة واحدة فقط. أول ما تخلص بتختفي وبتتقفل نهائي.",
	"whatsapp_pending": "مكافأة قناة واتساب لسه محددة — مستنية قرارك",
	"board_sub": "أول 100 مستخدم — الترتيب بنقاط النجوم",
	"lb_season": "الموسم الحالي",
	"lb_empty": "مفيش حد على اللوحة لسه — أول ما اللاعبين يدخلوا هيظهروا هنا.",
	"wd_sent": "الطلب وصل — هنراجعه ونحوّلك.",
	"code_copied": "اتنسخ الكود",
	"share_msg": "العب معايا Eg Sort واستخدم كود الدعوة %s",
	"lb_not_started": "الموسم لسه ما بدأش",
	"lb_payout": "وقت توزيع الجوائز",
	"lb_col_reward": "مكافأة",
	"lb_no_prize": "لسه",
	"lb_col_stars": "نقاط النجوم",
	"lb_col_player": "لاعب",
	"lb_more": "المزيد",
	"lb_convert_points": "تبادل النجوم حسب النقاط",
	"lb_convert_points_note": "كل 100 نقطة بتتحول لنجمة واحدة",
	"lb_convert_invites": "تبادل النجوم عن طريق الدعوة",
	"lb_convert_invites_note": "عدد محدد من الدعوات بيتحول لنجمة واحدة",
	"lb_last_season": "إجمالي أرباحك من الموسم الماضي",
	"lb_last_season_none": "مفيش موسم اتلعب لسه.",
	"lb_reset_by": "إعادة تعيين بواسطة",
	"cycle_title": "تصنيف الأسبوع",
	"cycle_pill": "ينتهي بعد 4 أيام 12 ساعة",
	"cycle_pill_live": "ينتهي بعد %s",
	"unit_d": "يوم",
	"unit_h": "ساعة",
	"unit_m": "دقيقة",
	"cycle_note": "كل تصنيف مدته 7 أيام، وبعدها الجوائز بتتوزع والتصنيف بيبدأ من جديد.",
	"invites_count": "%d دعوة",
	"prize_note": "الجوائز من 10,000 لحد 50. توزيع المراكز اللي بينهم مقترح مني — مش أرقامك، وتحتاج موافقتك.",
	"you": "(أنت)",
	"withdraw_gems": "سحب الجواهر",
	"withdraw_coins": "سحب العملات الخضراء",
	"withdraw_sub": "التحويل لفلوس حقيقية",
	"balance": "رصيدك",
	"gems_unit": "جوهرة",
	"coins_unit": "عملة خضراء",
	"min_note": "الحد الأدنى للسحب %s = %s جوهرة",
	"min_note_coins": "الحد الأدنى للسحب %s = %s عملة خضراء",
	"per_invite": "200 جوهرة على كل دعوة ناجحة",
	"ref_reward_label": "مكافأة كل دعوة",
	"ref_reward_note": "بتتحسب لما صاحبك يخلص مهام اليوم كله، وكل دعوة تتحسب مرة واحدة.",
	"ref_stage_1": "المكافأة الأولى",
	"ref_stage_2": "المكافأة التانية",
	"ref_stage_3": "المكافأة التالتة",
	"ref_stage_note": "بتتفتح لما صاحبك يوصل للمستوى",
	"ref_history_empty": "مفيش دعوات لسه — الكود بيتولد على الجهاز ومش مربوط بالحساب",
	"ref_history_title": "سجل الدعوات",
	"ref_state_new": "لسه ما بدأش",
	"ref_state_playing": "بدأ يلعب",
	"ref_state_reached": "وصل للمكافأة",
	"ref_earned": "اتحصل",
	"ref_state_pending": "مستني",
	"ref_state_counted": "اتحسبت",
	"ref_pending_wait": "مستني %s يخلص مهام اليوم",
	"ref_counted_paid": "%s جوهرة اتحسبت",
	"ref_welcome_line": "صاحبك بياخد %s جوهرة هدية أول ما يسجل",
	"ref_share_link": "شارك اللينك",
	"ref_code_hint": "لو اللينك مشتغلش، اكتب الكود ده في التسجيل",
	"ref_counted_title": "دعوات اتحسبت",
	"ref_pending_title": "دعوات مستنية",
	"ref_list_empty": "مفيش دعوات لسه — ابعت اللينك لأصحابك",
	"ref_counts_note": "الدعوة المستنية ما بتحسبش في الترتيب ولا في مهمة الدعوات.",
	"ref_code_field": "كود الدعوة (لو معاك)",
	"invite_waiting": "كود الدعوة محفوظ. هنحاول نربطه كل مرة تفتح التطبيق.",
	"invite_optional": "اختياري. لو معندكش كود، سيبها فاضية وكمّل عادي.",
	"invite_not_found": "مش لاقيين الكود ده دلوقتي. لو صح، هنحاول نربطه تلقائيًا.",
	"invite_bad_format": "الكود شكله مش صح. بص على الحروف والأرقام تاني.",
	"invite_done": "دعوتك اتربطت بحسابك.",
	"ref_history_note": "كل دعوة بتتحسب لوحدها، والمكافآت بتتفتح على مراحل.",
	"coins_free_note": "اكتب المبلغ اللي عايز تسحبه، والحد الأدنى 6 جنيه (600 جوهرة).",
	"coins_amount_label": "المبلغ بالجنيه",
	"coins_floor_note": "الحد الأدنى %s (600 جوهرة)",
	"once_50": "سحب 50 جنيه مرة واحدة",
	"method_phone": "رقم المحفظة",
	"method_name": "اسم المستلم",
	"rail_bank": "تحويل بنكي محلي",
	"method_iban": "رقم الحساب / IBAN",
	"method_holder": "اسم صاحب الحساب",
	"method_addr": "عنوان USDT (BEP20)",
	"route_binance": "بينانس — USDT (BEP20)",
	"lv_range": "%s - %s من %s مستوى",
	"lv_note": "الصفحة بتحمّل 25 مستوى بس في المرة، عشان تفضل سريعة لو المستويات بقت آلاف.",
	"amount_title": "المبلغ اللي عايز تسحبه",
	"all": "الكل",
	"method_title": "طريقة السحب",
	"method_pending": "تُحدد لاحقاً",
	"request_btn": "اطلب السحب",
	"hold_pending": "طلب سحب قيد المراجعة. الحساب مقفول لحد ما يتحل",
	"hold_cancel": "إلغاء الطلب",
	"hold_cancelled": "تم إلغاء الطلب",
	"claim_open": "عندك طلب سحب لسه مفتوح. اقفله الأول.",
	"act_rule": "الشرط: %d إعلان كل يوم من هنا، لمدة %s.",
	"act_progress": "خلصت %d من %s.",
	"act_today": "النهاردة: %d من %d إعلان.",
	"act_watch": "شاهد إعلان",
	"act_ad_unavailable": "الإعلان مش متاح دلوقتي.",
	"act_ready": "الشرط مكتمل.",
	"tamper_title": "النسخة دي مش النسخة الرسمية",
	"tamper_body": "التطبيق ده اتعدل بعد ما اتبنى. حمّل النسخة الرسمية عشان حسابك وفلوسك يفضلوا سليمين.",
	"tamper_download": "حمّل النسخة الرسمية",
	"req_details": "اكتب بيانات الاستلام الأول",
	"below_min": "رصيدك أقل من الحد الأدنى للسحب",
	"coins_fixed_note": "السحب بمبالغ ثابتة فقط: 6 و 12 و 30 جنيه، وكمان الرصيد كله.",
	"once_note": "مرة واحدة لكل حساب",
	"once_badge": "مرة واحدة",
	"code_title": "كود الدعوة بتاعك",
	"copy": "انسخ",
	"share_code": "شارك الكود",
	"invite_reward_note": "500 جوهرة لما توصل 3 دعوات",
	"invite_list_title": "دعواتك",
	"status_joined": "انضم",
	"status_pending": "لسه",
	"invite_rules_title": "إيه اللي يعتبر دعوة ناجحة؟ (مقترح، مستني موافقتك)",
	"rule_1": "المدعو يعمل حساب بجوجل",
	"rule_2": "يخلّص أول مستوى في اللعبة",
	"rule_3": "الحساب يفضل شغال 24 ساعة",
	"level_now": "المستوى الحالي",
	"level_next": "المستوى اللي جاي",
	"level_task_note": "من مهام النهارده: إكمال 15 مستوى",
	"referrals_note": "نظام الإحالات هيتكتب بالتفصيل بعد ما تقرر شروطه",
	"levels_note": "اللعبة نفسها لسه بتتبني. الشاشة دي بتوضح شكل المستويات بس.",
	"settings_title": "الإعدادات",
	"language": "اللغة",
	"currency": "العملة",
	"country": "بلد السحب",
	"country_note": "طريقة السحب بتتبع البلد. العملة بتحدد شكل الأرقام بس.",
	"settings_note": "الافتراضي لغة وبلد وعملة الموبايل، وتقدر تغيّر أي واحدة في أي وقت.",
	"fighter_p": "إيجيس",
	"fighter_a": "براكا",
	"punch": "لكمة",
	"jab": "لكمة",
	"hook": "خطافية",
	"elbow": "كوع",
	"block": "صد",
	"rematch": "ماتش تاني",
	"back_home": "الرئيسية",
	"you_win": "كسبت",
	"you_lose": "خسرت",
	"ko_text": "بالضربة القاضية",
	"time_text": "بالوقت",
	"round_1": "الجولة 1",
	"combo": "متتالية",
	"fight_go": "قاتل!",
	"fight": "القتال",
	"rates_note": "أسعار التحويل آخر تحديث ليها %s — للعرض بس، وكل الأرقام محفوظة بالجنيه المصري.",
	"demo_badge": "بيانات تجريبية",
	"back": "رجوع",
	"rate_line": "2,000 جوهرة = %s",
	"base_note": "العملة الأساسية: %s",
	"browser_test": "فتح المتصفح جوه اللعبة",
	"channel_missing": "رابط القناة مش متضاف لسه",
	"browser_unavailable": "المتصفح ده بيشتغل على نسخة الموبايل بس",
},
"en": {
	"addr_placeholder": "Your wallet address",
	"addr_invalid": "That is not a valid address - it must start with 0x and be 42 characters",
	"request_ok": "Request sent. It is reviewed and paid from the console",
	"roster_title": "Fighters",
	"roster_note": "Pick your fighter. Stats change how the shared move set hits and moves.",
	"fight_start": "Fight",
	"stat_pow": "Power",
	"stat_speed": "Speed",
	"stat_guard": "Guard",
	"fighter_mage": "Kessa",
	"fighter_rogue": "Vex",
	"fighter_hooded": "Shade",
	"role_balanced": "Balanced",
	"role_bruiser": "Bruiser",
	"role_zoning": "Zoner",
	"role_rush": "Rusher",
	"role_counter": "Counter",
	"tagline": "Play · Earn · Withdraw",
	"create_account": "Create your account",
	"signin_sub": "No password, no login form. One account per person, tied to your Google account and your device.",
	"google_btn": "Continue with Google",
	"signing_in": "Signing in…",
	"signed_in_as": "Signed in as",
	"player_id": "Player ID",
	"terms": "By continuing you agree to the terms and privacy policy.",
	"one_account_title": "One account per person",
	"account_title": "Account",
	"maint_title": "Down for maintenance",
	"maint_body": "We are fixing something and will be back shortly. Try again in a moment.",
	"maint_retry": "Try again",
	"net_title": "No internet",
	"net_body": "The game keeps playing. Anything you earn is saved here and sent by itself when the connection comes back.",
	"net_pending": "Waiting for the connection",
	"net_none": "Nothing is waiting. Everything has been sent.",
	"net_retry": "Try again",
	"net_still_off": "Still no connection",
	"net_sent": "Back online - sending what is waiting",
	"net_strip": "No internet - %d waiting",
	"net_landed": "Reward received",
	"net_spend_refused": "No internet - the purchase was refused. Try again when the connection is back.",
	"net_last_balance": "The balance you see is the last figure the server sent.",
	"earn_ad": "Ad reward",
	"earn_chest": "Progress chest",
	"earn_task": "Task reward",
	"earn_run": "Run reward",
	"earn_other": "Reward",
	"upg_short": "short %d gold",
	"task_unavailable": "Videos are not available yet",
	"task_soon": "soon",
	"upgrades_title": "Upgrades",
	"sort_level": "Level %d",
	"sort_score": "Score",
	"sort_win": "Level clear!",
	"sort_lose": "The tray is full",
	"sort_next": "Next level",
	"sort_again": "Try again",
	"sort_home": "Home",
	"cat_weapons": "Weapons",
	"cat_power": "Power",
	"cat_squad": "Squad size",
	"cat_vehicles": "Vehicles",
	"upg_weapons": "Faster weapon",
	"upg_weapons_e": "Faster fire: +2 shots per second",
	"upg_power": "Firepower",
	"upg_power_e": "More damage: +15 per shot",
	"upg_squad": "One more soldier",
	"upg_squad_e": "One extra soldier in the line from the start of the run",
	"upg_vehicles": "Vehicle",
	"upg_vehicles_e": "An armoured vehicle in the column, in every run",
	"hud_boss": "BOSS",
	"hud_fire": "FIRE RATE",
	"hud_dmg": "DAMAGE",
	"hud_rev": "REVENUE",
	"hud_upgrade": "UPGRADE",
	"hud_clear": "LEVEL CLEAR",
	"hud_collect": "COLLECT",
	"hud_paused": "PAUSED",
	"hud_resume": "RESUME",
	"hud_lost": "SQUAD LOST",
	"log_gems_title": "Gems withdrawals",
	"log_coins_title": "Green coin withdrawals",
	"log_section": "Withdrawal history",
	"log_empty": "No withdrawals yet",
	"log_pending": "Under review",
	"log_paid": "Paid",
	"log_declined": "Declined",
	"log_receipt": "Receipt",
	"log_worth": "worth",
	"hud_end_coins": "+%s green coins",
	"hud_end_kills": "%d kills",
	"run_giant": "GIANT",
	"run_stage": "STAGE %d / %d",
	"ad_title": "Advertisement",
	"ad_stand_body": "The real ad opens on the phone, inside the ad page. This screen stands in for it.",
	"ad_stand_tag": "placement: %s",
	"upg_note": "Gold comes from kills in play. Prices and choices are my proposal, not your design.",
	"upg_owned": "Owned",
	"upg_buy": "Buy",
	"gold_unit": "gold",
	"not_signed_in": "Not signed in",
	"sign_out": "Sign out",
	"one_account_body": "If you delete the game and install it again, it opens the same account with the same balance.",
	"hero_title": "This week's leaderboard prize",
	"hero_sub": "For first place. The board resets every 7 days and pays the top 100.",
	"hero_sub_live": "For first place. The prizes are paid to the top 100 when the season ends.",
	"home_preview": "Preview — the board and the prizes have no server behind them yet",
	"greeting": "Hello ",
	"start_play": "Start playing",
	"tasks": "Tasks",
	"referrals": "Referrals",
	"levels": "Levels",
	"leaderboard": "Leaderboard",
	"settings": "Settings",
	"tasks_title": "Tasks",
	"tasks_sub": "Resets every day after 12 AM",
	"progress_title": "Progress",
	"progress_note": "Reach 25, 50, 75 or 100 and you get 100 gems each time.",
	"today_tasks": "Today's tasks",
	"start": "Start",
	"claim": "Collect",
	"time_left": "Time left",
	"done": "Done",
	"task_ads": "Watch 10 ads",
	"task_levels": "Complete 15 levels",
	"task_videos20": "Watch 20 videos",
	"task_online": "Stay online 30 minutes",
	"task_invite": "Invite 3 friends",
	"task_videos": "Watch 15 videos",
	"task_whatsapp": "Join the WhatsApp channel",
	"minutes": "min",
	"one_time_note": "Each task can be done once. When it is finished it disappears and locks for good.",
	"whatsapp_pending": "The WhatsApp channel reward is not set yet - waiting on your decision",
	"board_sub": "Top 100 users - ranked by star points",
	"lb_season": "Current season",
	"lb_empty": "Nobody is on the board yet - players appear here as they join.",
	"wd_sent": "Request received - we will review it and pay.",
	"code_copied": "Code copied",
	"share_msg": "Play Eg Sort with me, use my invite code %s",
	"lb_not_started": "The season has not started yet",
	"lb_payout": "Prize payout",
	"lb_col_reward": "Reward",
	"lb_no_prize": "Not yet",
	"lb_col_stars": "Star points",
	"lb_col_player": "Player",
	"lb_more": "More",
	"lb_convert_points": "Stars from points",
	"lb_convert_points_note": "Every 100 AP points turns into one star",
	"lb_convert_invites": "Stars from invites",
	"lb_convert_invites_note": "A set number of invites turns into one star",
	"lb_last_season": "Your total from last season",
	"lb_last_season_none": "No season has been played yet.",
	"lb_reset_by": "Resets in",
	"cycle_title": "This week's leaderboard",
	"cycle_pill": "Ends in 4 days 12 hours",
	"cycle_pill_live": "Ends in %s",
	"unit_d": "d",
	"unit_h": "h",
	"unit_m": "m",
	"cycle_note": "Each leaderboard runs 7 days, then prizes are paid out and a new one starts.",
	"invites_count": "%d invites",
	"prize_note": "Prizes run from 10,000 down to 50. The split for the ranks in between is my proposal, not your numbers, and needs your approval.",
	"you": "(you)",
	"withdraw_gems": "Withdraw gems",
	"withdraw_coins": "Withdraw green coins",
	"withdraw_sub": "Convert to real money",
	"balance": "Your balance",
	"gems_unit": "gems",
	"coins_unit": "green coins",
	"min_note": "Minimum withdrawal %s = %s gems",
	"min_note_coins": "Minimum withdrawal %s = %s green coins",
	"per_invite": "200 gems for every successful invite",
	"ref_reward_label": "Reward per invite",
	"ref_reward_note": "It counts when your friend finishes all of today's tasks. One invite, one count.",
	"ref_stage_1": "First reward",
	"ref_stage_2": "Second reward",
	"ref_stage_3": "Third reward",
	"ref_stage_note": "Unlocks when your friend reaches the level",
	"ref_history_empty": "No invites yet — the code is made on this phone and is not linked to your account",
	"ref_history_title": "Invite history",
	"ref_state_new": "Not started yet",
	"ref_state_playing": "Playing now",
	"ref_state_reached": "Reached a reward",
	"ref_earned": "Earned",
	"ref_state_pending": "Pending",
	"ref_state_counted": "Counted",
	"ref_pending_wait": "Waiting for %s to finish today's tasks",
	"ref_counted_paid": "%s جوهرة اتحسبت",
	"ref_welcome_line": "Your friend gets %s gems as a welcome when they sign up",
	"ref_share_link": "Share the link",
	"ref_code_hint": "If the link did not work, type this code at sign-up",
	"ref_counted_title": "Counted invites",
	"ref_pending_title": "Pending invites",
	"ref_list_empty": "No invites yet - send the link to your friends",
	"ref_counts_note": "A pending invite counts for nothing: not the leaderboard, not the invite task.",
	"ref_code_field": "Invite code (if you have one)",
	"invite_waiting": "Your invite code is saved. It will be attached the next time the app opens.",
	"invite_optional": "Optional. If you do not have a code, leave it empty and continue.",
	"invite_not_found": "We cannot find that code right now. If it is right, we will attach it automatically.",
	"invite_bad_format": "That code does not look right. Check the letters and numbers again.",
	"invite_done": "Your invite is attached to your account.",
	"ref_history_note": "Each invite counts on its own. Rewards unlock in stages.",
	"coins_free_note": "Enter the amount you want. Minimum 6 EGP (600 gems).",
	"coins_amount_label": "Amount in EGP",
	"coins_floor_note": "Minimum %s (600 gems)",
	"once_50": "Withdraw 50 EGP once",
	"method_phone": "Wallet phone number",
	"method_name": "Recipient name",
	"rail_bank": "Local bank transfer",
	"method_iban": "IBAN / account number",
	"method_holder": "Account holder name",
	"method_addr": "USDT address (BEP20)",
	"route_binance": "Binance - USDT (BEP20)",
	"lv_range": "%s - %s of %s levels",
	"lv_note": "The page loads 25 levels at a time so it stays fast with thousands of levels.",
	"amount_title": "How much to withdraw",
	"all": "All",
	"method_title": "Withdrawal method",
	"method_pending": "To be decided",
	"request_btn": "Request withdrawal",
	"hold_pending": "A withdrawal is pending. The balance is locked until it is settled",
	"hold_cancel": "Cancel the request",
	"hold_cancelled": "The request was cancelled",
	"claim_open": "You already have a claim open. Cancel it first.",
	"act_rule": "Requirement: %d ads a day from here, for %s.",
	"act_progress": "Done: %d of %s.",
	"act_today": "Today: %d of %d ads.",
	"act_watch": "Watch an ad",
	"act_ad_unavailable": "The ad isn't available right now.",
	"act_ready": "Requirement met.",
	"tamper_title": "This is not the official build",
	"tamper_body": "This copy of the app was changed after it was built. Download the official version so your account and your balance stay safe.",
	"tamper_download": "Download the official version",
	"req_details": "Enter the details to pay to first",
	"below_min": "Your balance is below the minimum withdrawal",
	"coins_fixed_note": "Fixed amounts only: 6, 12 and 30 EGP, plus the whole balance.",
	"once_note": "Once per account",
	"once_badge": "once",
	"code_title": "Your invite code",
	"copy": "Copy",
	"share_code": "Share the code",
	"invite_reward_note": "500 gems when you reach 3 invites",
	"invite_list_title": "Your invites",
	"status_joined": "Joined",
	"status_pending": "Pending",
	"invite_rules_title": "What counts as a successful invite (proposal, needs your approval)",
	"rule_1": "The invitee signs up with Google",
	"rule_2": "They finish their first level",
	"rule_3": "The account stays active for 24 hours",
	"level_now": "Current level",
	"level_next": "Next level",
	"level_task_note": "Today's task: complete 15 levels",
	"referrals_note": "Referral terms will be written once you decide them",
	"levels_note": "The game itself is still being built. This screen only shows the level structure.",
	"settings_title": "Settings",
	"language": "Language",
	"currency": "Currency",
	"country": "Payout country",
	"country_note": "The payout method follows your country. The currency only changes how amounts are shown.",
	"settings_note": "Defaults to your phone's language, country and currency. You can change any of them at any time.",
	"fighter_p": "Aegis",
	"fighter_a": "Brakka",
	"punch": "Punch",
	"jab": "Jab",
	"hook": "Hook",
	"elbow": "Elbow",
	"block": "Block",
	"rematch": "Rematch",
	"back_home": "Home",
	"you_win": "You win",
	"you_lose": "You lose",
	"ko_text": "Knockout",
	"time_text": "Time up",
	"round_1": "Round 1",
	"combo": "combo",
	"fight_go": "FIGHT!",
	"fight": "Fight",
	"rates_note": "Exchange rates, last updated %s. Display only: every amount is stored in Egyptian pounds.",
	"demo_badge": "Demo data",
	"back": "Back",
	"rate_line": "2,000 gems = %s",
	"base_note": "Base currency: %s",
	"browser_test": "Open the in-app browser",
	"channel_missing": "The channel link is not set yet",
	"browser_unavailable": "The in-app browser only runs on the phone build",
},
"tr": {
	"addr_placeholder": "Cüzdan adresini yaz",
	"addr_invalid": "Adres geçerli değil - 0x ile başlamalı ve 42 karakter olmalı",
	"request_ok": "Talep gönderildi. Panelden incelenip ödenir",
	"roster_title": "Dövüşçüler",
	"roster_note": "Dövüşçünü seç. Değerler vuruş gücünü ve hızını değiştirir.",
	"fight_start": "Dövüş",
	"stat_pow": "Güç",
	"stat_speed": "Hız",
	"stat_guard": "Savunma",
	"fighter_mage": "Kessa",
	"fighter_rogue": "Vex",
	"fighter_hooded": "Shade",
	"role_balanced": "Dengeli",
	"role_bruiser": "Vurucu",
	"role_zoning": "Menzilci",
	"role_rush": "Atakçı",
	"role_counter": "Karşı",
	"tagline": "Oyna · Kazan · Çek",
	"create_account": "Hesabını oluştur",
	"signin_sub": "Şifre yok, giriş formu yok. Kişi başı tek hesap; Google hesabına ve cihazına bağlı.",
	"google_btn": "Google ile devam et",
	"signing_in": "Giriş yapılıyor…",
	"signed_in_as": "Giriş yapıldı:",
	"player_id": "Oyuncu kimliği",
	"terms": "Devam ederek koşulları ve gizlilik politikasını kabul etmiş olursun.",
	"one_account_title": "Kişi başı tek hesap",
	"account_title": "Hesap",
	"maint_title": "Bakım çalışması",
	"maint_body": "Bir şeyi düzeltiyoruz, kısa süre içinde döneceğiz.",
	"maint_retry": "Tekrar dene",
	"net_title": "İnternet yok",
	"net_body": "Oyun oynanmaya devam eder. Kazandığın her şey burada saklanır ve bağlantı gelince kendiliğinden gönderilir.",
	"net_pending": "Bağlantı bekleniyor",
	"net_none": "Bekleyen bir şey yok. Her şey gönderildi.",
	"net_retry": "Tekrar dene",
	"net_still_off": "Hâlâ bağlantı yok",
	"net_sent": "Bağlantı geldi - bekleyenler gönderiliyor",
	"net_strip": "İnternet yok - %d bekliyor",
	"net_landed": "Ödül hesaba geçti",
	"net_spend_refused": "İnternet yok - satın alma reddedildi. Bağlantı gelince tekrar dene.",
	"net_last_balance": "Gördüğün bakiye sunucunun gönderdiği son rakamdır.",
	"earn_ad": "Reklam ödülü",
	"earn_chest": "İlerleme sandığı",
	"earn_task": "Görev ödülü",
	"earn_run": "Tur ödülü",
	"earn_other": "Ödül",
	"upg_short": "%d altın eksik",
	"task_unavailable": "Videolar henüz yok",
	"task_soon": "yakında",
	"upgrades_title": "Yükseltmeler",
	"sort_level": "Seviye %d",
	"sort_score": "Puan",
	"sort_win": "Seviye tamam!",
	"sort_lose": "Tepsi doldu",
	"sort_next": "Sonraki seviye",
	"sort_again": "Tekrar dene",
	"sort_home": "Ana sayfa",
	"cat_weapons": "Silahlar",
	"cat_power": "Güç",
	"cat_squad": "Birlik sayısı",
	"cat_vehicles": "Araçlar",
	"upg_weapons": "Daha hızlı silah",
	"upg_weapons_e": "Daha hızlı ateş: saniyede +2",
	"upg_power": "Ateş gücü",
	"upg_power_e": "Daha çok hasar: atış başına +15",
	"upg_squad": "Bir asker daha",
	"upg_squad_e": "Koşu başında bir asker fazla",
	"upg_vehicles": "Araç",
	"upg_vehicles_e": "Her koşuda kolonda zırhlı bir araç",
	"hud_boss": "PATRON",
	"hud_fire": "ATIŞ HIZI",
	"hud_dmg": "HASAR",
	"hud_rev": "GELİR",
	"hud_upgrade": "YÜKSELT",
	"hud_clear": "BÖLÜM BİTTİ",
	"hud_collect": "TOPLA",
	"hud_paused": "DURAKLADI",
	"hud_resume": "DEVAM",
	"hud_lost": "KADRO KAYIP",
	"log_gems_title": "Mücevher çekimleri",
	"log_coins_title": "Yeşil coin çekimleri",
	"log_section": "Çekim geçmişi",
	"log_empty": "Henüz çekim yok",
	"log_pending": "İnceleniyor",
	"log_paid": "Ödendi",
	"log_declined": "Reddedildi",
	"log_receipt": "Makbuz",
	"log_worth": "değerinde",
	"hud_end_coins": "+%s yeşil coin",
	"hud_end_kills": "%d öldürme",
	"run_giant": "DEV",
	"run_stage": "AŞAMA %d / %d",
	"ad_title": "Reklam",
	"ad_stand_body": "Gerçek reklam telefonda reklam sayfasında açılır. Bu ekran onun yerini tutuyor.",
	"ad_stand_tag": "yer: %s",
	"upg_note": "Altın oyunda öldürmelerden gelir. Fiyatlar ve seçimler benim önerim.",
	"upg_owned": "Açık",
	"upg_buy": "Satın al",
	"gold_unit": "altın",
	"not_signed_in": "Giriş yapılmadı",
	"sign_out": "Çıkış yap",
	"one_account_body": "Oyunu silip yeniden yüklersen aynı hesap ve aynı bakiye açılır.",
	"hero_title": "Bu haftanın ödülü",
	"hero_sub": "Birincilik için. Sıralama her 7 günde yenilenir ve ilk 100'e ödeme yapılır.",
	"hero_sub_live": "Birincilik için. Ödüller sezon bittiğinde ilk 100'e ödenir.",
	"home_preview": "Önizleme — sıralamanın ve ödüllerin arkasında henüz sunucu yok",
	"greeting": "Merhaba ",
	"start_play": "Oynamaya başla",
	"tasks": "Görevler",
	"referrals": "Davetler",
	"levels": "Seviyeler",
	"leaderboard": "Sıralama",
	"settings": "Ayarlar",
	"tasks_title": "Görevler",
	"tasks_sub": "Her gün gece 12'den sonra yenilenir",
	"progress_title": "İlerleme",
	"progress_note": "25, 50, 75 veya 100'e ulaştığında her seferinde 100 elmas alırsın.",
	"today_tasks": "Bugünün görevleri",
	"start": "Başla",
	"claim": "Al",
	"time_left": "Kalan süre",
	"done": "Tamam",
	"task_ads": "10 reklam izle",
	"task_levels": "15 seviye tamamla",
	"task_videos20": "20 video izle",
	"task_online": "30 dakika çevrimiçi kal",
	"task_invite": "3 arkadaşını davet et",
	"task_videos": "15 video izle",
	"task_whatsapp": "WhatsApp kanalına katıl",
	"minutes": "dk",
	"one_time_note": "Her görev bir kez yapılır. Bittiğinde kaybolur ve bir daha açılmaz.",
	"whatsapp_pending": "WhatsApp kanalı ödülü henüz belirlenmedi - senin kararını bekliyor",
	"board_sub": "İlk 100 kullanıcı - yıldız puanına göre sıralanır",
	"lb_season": "Bu sezon",
	"lb_empty": "Tabloda henüz kimse yok - oyuncular katıldıkça burada görünür.",
	"wd_sent": "Talep alındı - inceleyip ödeyeceğiz.",
	"code_copied": "Kod kopyalandı",
	"share_msg": "Benimle Eg Sort oyna, davet kodum %s",
	"lb_not_started": "Sezon henüz başlamadı",
	"lb_payout": "Ödül zamanı",
	"lb_col_reward": "Ödül",
	"lb_no_prize": "Henüz yok",
	"lb_col_stars": "Yıldız puanı",
	"lb_col_player": "Oyuncu",
	"lb_more": "Daha fazla",
	"lb_convert_points": "Puanla yıldız",
	"lb_convert_points_note": "Her 100 AP puanı bir yıldıza döner",
	"lb_convert_invites": "Davetle yıldız",
	"lb_convert_invites_note": "Belirli sayıda davet bir yıldıza döner",
	"lb_last_season": "Geçen sezon toplamın",
	"lb_last_season_none": "Henüz oynanmış bir sezon yok.",
	"lb_reset_by": "Sıfırlanma",
	"cycle_title": "Bu haftanın sıralaması",
	"cycle_pill": "4 gün 12 saat kaldı",
	"cycle_pill_live": "%s kaldı",
	"unit_d": "g",
	"unit_h": "s",
	"unit_m": "dk",
	"cycle_note": "Her sıralama 7 gün sürer, sonra ödüller dağıtılır ve yenisi başlar.",
	"invites_count": "%d davet",
	"prize_note": "Ödüller 10.000'den 50'ye kadar iner. Aradaki sıraların paylaşımı benim önerim, senin rakamların değil; onayın gerekiyor.",
	"you": "(sen)",
	"withdraw_gems": "Elmas çek",
	"withdraw_coins": "Yeşil coin çek",
	"withdraw_sub": "Gerçek paraya çevir",
	"balance": "Bakiyen",
	"gems_unit": "elmas",
	"coins_unit": "yeşil coin",
	"min_note": "En az çekim %s = %s elmas",
	"min_note_coins": "En az çekim %s = %s yeşil coin",
	"per_invite": "Her başarılı davette 200 elmas",
	"ref_reward_label": "Davet başına ödül",
	"ref_reward_note": "Arkadaşın bugünün bütün görevlerini bitirince sayılır. Bir davet, bir kez.",
	"ref_stage_1": "İlk ödül",
	"ref_stage_2": "İkinci ödül",
	"ref_stage_3": "Üçüncü ödül",
	"ref_stage_note": "Arkadaşın seviyeye ulaşınca açılır",
	"ref_history_empty": "Henüz davet yok — kod bu telefonda üretiliyor ve hesabına bağlı değil",
	"ref_history_title": "Davet geçmişi",
	"ref_state_new": "Henüz başlamadı",
	"ref_state_playing": "Şimdi oynuyor",
	"ref_state_reached": "Ödüle ulaştı",
	"ref_earned": "Kazanılan",
	"ref_state_pending": "Bekliyor",
	"ref_state_counted": "Sayıldı",
	"ref_pending_wait": "%s bugünün görevlerini bitirmesi bekleniyor",
	"ref_counted_paid": "%s جوهرة اتحسبت",
	"ref_welcome_line": "Arkadaşın kayıt olunca %s elmas hediye alır",
	"ref_share_link": "Bağlantıyı paylaş",
	"ref_code_hint": "Bağlantı çalışmadıysa kayıtta bu kodu yaz",
	"ref_counted_title": "Sayılan davetler",
	"ref_pending_title": "Bekleyen davetler",
	"ref_list_empty": "Henüz davet yok - bağlantıyı arkadaşlarına gönder",
	"ref_counts_note": "Bekleyen davet hiçbir yerde sayılmaz: ne sıralamada ne davet görevinde.",
	"ref_code_field": "Davet kodu (varsa)",
	"invite_waiting": "Davet kodun kaydedildi. Uygulama her açıldığında tekrar denenecek.",
	"invite_optional": "İsteğe bağlı. Kodun yoksa boş bırakıp devam edebilirsin.",
	"invite_not_found": "Bu kodu şu an bulamıyoruz. Doğruysa otomatik olarak bağlayacağız.",
	"invite_bad_format": "Bu kod doğru görünmüyor. Harfleri ve sayıları tekrar kontrol et.",
	"invite_done": "Davetin hesabına bağlandı.",
	"ref_history_note": "Her davet kendi sayılır. Ödüller aşamalarda açılır.",
	"coins_free_note": "İstediğin tutarı gir. En az 6 EGP (600 elmas).",
	"coins_amount_label": "Tutar (EGP)",
	"coins_floor_note": "En az %s (600 elmas)",
	"once_50": "50 EGP'yi bir kez çek",
	"method_phone": "Cüzdan telefon numarası",
	"method_name": "Alıcı adı",
	"rail_bank": "Yerel banka havalesi",
	"method_iban": "IBAN / hesap numarası",
	"method_holder": "Hesap sahibinin adı",
	"method_addr": "USDT adresi (BEP20)",
	"route_binance": "Binance - USDT (BEP20)",
	"lv_range": "%s - %s / %s seviye",
	"lv_note": "Sayfa seferde 25 seviye yükler, böylece binlerce seviyede de hızlı kalır.",
	"amount_title": "Ne kadar çekeceksin",
	"all": "Tümü",
	"method_title": "Çekim yöntemi",
	"method_pending": "Sonra belirlenecek",
	"request_btn": "Çekim talebi",
	"hold_pending": "Bir çekim talebi bekliyor. Bakiye sonuçlanana kadar kilitli",
	"hold_cancel": "Talebi iptal et",
	"hold_cancelled": "Talep iptal edildi",
	"claim_open": "Açık bir çekim talebin var. Önce onu iptal et.",
	"act_rule": "Şart: buradan her gün %d reklam, %s boyunca.",
	"act_progress": "Tamamlanan: %d / %s.",
	"act_today": "Bugün: %d / %d reklam.",
	"act_watch": "Reklam izle",
	"act_ad_unavailable": "Reklam şu an kullanılamıyor.",
	"act_ready": "Şart tamam.",
	"tamper_title": "Bu resmi sürüm değil",
	"tamper_body": "Bu uygulama derlendikten sonra değiştirilmiş. Hesabın ve bakiyen güvende kalsın diye resmi sürümü indir.",
	"tamper_download": "Resmi sürümü indir",
	"req_details": "Önce ödeme bilgilerini gir",
	"below_min": "Bakiyen en az çekim tutarının altında",
	"coins_fixed_note": "Sadece sabit tutarlar: 6, 12 ve 30 EGP, ayrıca tüm bakiye.",
	"once_note": "Hesap başına bir kez",
	"once_badge": "bir kez",
	"code_title": "Davet kodun",
	"copy": "Kopyala",
	"share_code": "Kodu paylaş",
	"invite_reward_note": "3 davete ulaşınca 500 elmas",
	"invite_list_title": "Davetlerin",
	"status_joined": "Katıldı",
	"status_pending": "Bekliyor",
	"invite_rules_title": "Başarılı davet ne sayılır (öneri, onayın gerekiyor)",
	"rule_1": "Davet edilen kişi Google ile kaydolur",
	"rule_2": "İlk seviyesini bitirir",
	"rule_3": "Hesap 24 saat aktif kalır",
	"level_now": "Şu anki seviye",
	"level_next": "Sonraki seviye",
	"level_task_note": "Bugünün görevi: 15 seviye tamamla",
	"referrals_note": "Davet koşulları sen karar verdiğinde yazılacak",
	"levels_note": "Oyunun kendisi hâlâ yapım aşamasında. Bu ekran yalnızca seviye yapısını gösterir.",
	"settings_title": "Ayarlar",
	"language": "Dil",
	"currency": "Para birimi",
	"country": "Ödeme ülkesi",
	"country_note": "Ödeme yöntemi ülkene göre belirlenir. Para birimi yalnızca tutarların nasıl gösterildiğini değiştirir.",
	"settings_note": "Varsayılan olarak telefonunun dilini, ülkesini ve para birimini alır. İstediğin zaman değiştirebilirsin.",
	"fighter_p": "Aegis",
	"fighter_a": "Brakka",
	"punch": "Yumruk",
	"jab": "Cep",
	"hook": "Kanca",
	"elbow": "Dirsek",
	"block": "Blok",
	"rematch": "Rövanş",
	"back_home": "Ana sayfa",
	"you_win": "Kazandın",
	"you_lose": "Kaybettin",
	"ko_text": "Nakavt",
	"time_text": "Süre bitti",
	"round_1": "1. raunt",
	"combo": "kombo",
	"fight_go": "DÖVÜŞ!",
	"fight": "Dövüş",
	"rates_note": "Döviz kurları en son %s tarihinde güncellendi. Yalnızca gösterim içindir; her tutar Mısır poundu olarak saklanır.",
	"demo_badge": "Demo veri",
	"back": "Geri",
	"rate_line": "2,000 elmas = %s",
	"base_note": "Ana para birimi: %s",
	"browser_test": "Uygulama içi tarayıcıyı aç",
	"channel_missing": "Kanal bağlantısı henüz eklenmedi",
	"browser_unavailable": "Uygulama içi tarayıcı yalnızca telefon sürümünde çalışır",
},
"hi": {
	"addr_placeholder": "अपना वॉलेट पता लिखें",
	"addr_invalid": "पता सही नहीं है - 0x से शुरू होकर 42 अक्षर का होना चाहिए",
	"request_ok": "अनुरोध भेज दिया गया। इसे पैनल से देखा और भुगतान किया जाता है",
	"roster_title": "लड़ाके",
	"roster_note": "अपना लड़ाका चुनें। आँकड़े चाल की ताकत और गति बदलते हैं।",
	"fight_start": "लड़ो",
	"stat_pow": "ताकत",
	"stat_speed": "गति",
	"stat_guard": "रक्षा",
	"fighter_mage": "केसा",
	"fighter_rogue": "वेक्स",
	"fighter_hooded": "शेड",
	"role_balanced": "संतुलित",
	"role_bruiser": "ताकतवर",
	"role_zoning": "दूरी",
	"role_rush": "तेज़ हमला",
	"role_counter": "पलटवार",
	"tagline": "खेलें · कमाएँ · निकालें",
	"create_account": "अपना खाता बनाएँ",
	"signin_sub": "बिना पासवर्ड, बिना लॉगिन। एक व्यक्ति, एक खाता — आपके Google खाते और डिवाइस से जुड़ा।",
	"google_btn": "Google खाते से जारी रखें",
	"signing_in": "साइन इन हो रहा है…",
	"signed_in_as": "इस रूप में साइन इन:",
	"player_id": "खिलाड़ी आईडी",
	"terms": "जारी रखने पर आप शर्तें और गोपनीयता नीति स्वीकार करते हैं।",
	"one_account_title": "एक व्यक्ति, एक खाता",
	"account_title": "खाता",
	"maint_title": "रखरखाव चल रहा है",
	"maint_body": "हम कुछ ठीक कर रहे हैं, जल्द वापस आएंगे।",
	"maint_retry": "फिर कोशिश करें",
	"net_title": "इंटरनेट नहीं है",
	"net_body": "खेल चलता रहेगा। जो कुछ भी कमाओगे वह यहाँ सुरक्षित रहेगा और कनेक्शन आते ही अपने आप भेज दिया जाएगा।",
	"net_pending": "कनेक्शन का इंतज़ार",
	"net_none": "कुछ भी इंतज़ार में नहीं है। सब भेज दिया गया।",
	"net_retry": "फिर कोशिश करें",
	"net_still_off": "अभी भी कनेक्शन नहीं",
	"net_sent": "कनेक्शन आ गया - इंतज़ार में पड़ा सब भेजा जा रहा है",
	"net_strip": "इंटरनेट नहीं - %d इंतज़ार में",
	"net_landed": "इनाम मिल गया",
	"net_spend_refused": "इंटरनेट नहीं - खरीद रद्द हुई। कनेक्शन आने पर फिर कोशिश करें।",
	"net_last_balance": "जो बैलेंस दिख रहा है वह सर्वर से आया आखिरी आंकड़ा है।",
	"earn_ad": "विज्ञापन इनाम",
	"earn_chest": "प्रगति संदूक",
	"earn_task": "टास्क इनाम",
	"earn_run": "रन इनाम",
	"earn_other": "इनाम",
	"upg_short": "%d सोना कम",
	"task_unavailable": "वीडियो अभी उपलब्ध नहीं",
	"task_soon": "जल्द",
	"upgrades_title": "अपग्रेड",
	"sort_level": "स्तर %d",
	"sort_score": "स्कोर",
	"sort_win": "स्तर पूरा!",
	"sort_lose": "ट्रे भर गई",
	"sort_next": "अगला स्तर",
	"sort_again": "फिर कोशिश करें",
	"sort_home": "होम",
	"cat_weapons": "हथियार",
	"cat_power": "ताकत",
	"cat_squad": "सैनिक संख्या",
	"cat_vehicles": "वाहन",
	"upg_weapons": "तेज़ हथियार",
	"upg_weapons_e": "तेज़ फ़ायर: +2 प्रति सेकंड",
	"upg_power": "फ़ायरपावर",
	"upg_power_e": "ज़्यादा नुकसान: +15 प्रति गोली",
	"upg_squad": "एक और सैनिक",
	"upg_squad_e": "दौड़ की शुरुआत में एक सैनिक ज़्यादा",
	"upg_vehicles": "वाहन",
	"upg_vehicles_e": "हर रन में काफ़िले में एक बख़्तरबंद गाड़ी",
	"hud_boss": "बॉस",
	"hud_fire": "फ़ायर रेट",
	"hud_dmg": "नुकसान",
	"hud_rev": "कमाई",
	"hud_upgrade": "अपग्रेड",
	"hud_clear": "लेवल पूरा",
	"hud_collect": "इकट्ठा करें",
	"hud_paused": "रुका हुआ",
	"hud_resume": "जारी रखें",
	"hud_lost": "स्क्वाड हार गया",
	"log_gems_title": "जेम निकासी",
	"log_coins_title": "ग्रीन कॉइन निकासी",
	"log_section": "निकासी इतिहास",
	"log_empty": "अभी कोई निकासी नहीं",
	"log_pending": "समीक्षा में",
	"log_paid": "भुगतान हुआ",
	"log_declined": "अस्वीकृत",
	"log_receipt": "रसीद",
	"log_worth": "मूल्य",
	"hud_end_coins": "+%s ग्रीन कॉइन",
	"hud_end_kills": "%d मारे",
	"run_giant": "विशाल",
	"run_stage": "चरण %d / %d",
	"ad_title": "विज्ञापन",
	"ad_stand_body": "असली विज्ञापन फ़ोन पर विज्ञापन पेज में खुलता है। यह स्क्रीन उसकी जगह है।",
	"ad_stand_tag": "जगह: %s",
	"upg_note": "सोना खेल में मार से मिलता है। कीमतें और चुनाव मेरा प्रस्ताव हैं।",
	"upg_owned": "खरीदा",
	"upg_buy": "खरीदें",
	"gold_unit": "सोना",
	"not_signed_in": "साइन इन नहीं है",
	"sign_out": "साइन आउट",
	"one_account_body": "गेम हटाकर दोबारा इंस्टॉल करने पर वही खाता और वही बैलेंस खुलेगा।",
	"hero_title": "इस हफ़्ते का इनाम",
	"hero_sub": "पहले स्थान के लिए। रैंकिंग हर 7 दिन में नई, और टॉप 100 को इनाम मिलता है।",
	"hero_sub_live": "पहले स्थान के लिए। सीज़न खत्म होने पर टॉप 100 को इनाम मिलता है।",
	"home_preview": "प्रीव्यू — रैंकिंग और इनाम के पीछे अभी कोई सर्वर नहीं है",
	"greeting": "नमस्ते ",
	"start_play": "खेलना शुरू करें",
	"tasks": "टास्क",
	"referrals": "रेफ़रल",
	"levels": "लेवल",
	"leaderboard": "लीडरबोर्ड",
	"settings": "सेटिंग्स",
	"tasks_title": "टास्क",
	"tasks_sub": "रोज़ रात 12 बजे के बाद नए",
	"progress_title": "प्रगति बार",
	"progress_note": "25, 50, 75 या 100 पर पहुँचने पर हर बार 100 रत्न।",
	"today_tasks": "आज के टास्क",
	"start": "शुरू",
	"claim": "प्राप्त करें",
	"time_left": "बाकी समय",
	"done": "पूरा",
	"task_ads": "10 विज्ञापन देखें",
	"task_levels": "15 स्तर पूरे करें",
	"task_videos20": "20 वीडियो देखें",
	"task_online": "30 मिनट ऑनलाइन रहें",
	"task_invite": "3 दोस्तों को आमंत्रित करें",
	"task_videos": "15 वीडियो देखें",
	"task_whatsapp": "WhatsApp चैनल से जुड़ें",
	"minutes": "मिनट",
	"one_time_note": "हर टास्क सिर्फ़ एक बार। पूरा होने पर हमेशा के लिए हट जाता है।",
	"whatsapp_pending": "WhatsApp चैनल टास्क का इनाम तय नहीं हुआ — आपके फ़ैसले का इंतज़ार",
	"board_sub": "टॉप 100 — रैंकिंग स्टार पॉइंट्स से",
	"lb_season": "मौजूदा सीज़न",
	"lb_empty": "बोर्ड पर अभी कोई नहीं है - खिलाड़ी जुड़ते ही यहाँ दिखेंगे।",
	"wd_sent": "अनुरोध मिल गया - हम जाँच कर भुगतान करेंगे।",
	"code_copied": "कोड कॉपी हो गया",
	"share_msg": "मेरे साथ Eg Sort खेलें, मेरा इनवाइट कोड %s",
	"lb_not_started": "सीज़न अभी शुरू नहीं हुआ",
	"lb_payout": "इनाम का समय",
	"lb_col_reward": "इनाम",
	"lb_no_prize": "अभी नहीं",
	"lb_col_stars": "स्टार अंक",
	"lb_col_player": "खिलाड़ी",
	"lb_more": "और",
	"lb_convert_points": "अंकों से सितारे",
	"lb_convert_points_note": "हर 100 AP अंक एक सितारा बनते हैं",
	"lb_convert_invites": "इनवाइट से सितारे",
	"lb_convert_invites_note": "तय संख्या में इनवाइट एक सितारा बनते हैं",
	"lb_last_season": "पिछले सीज़न का कुल",
	"lb_last_season_none": "अभी कोई सीज़न नहीं खेला गया।",
	"lb_reset_by": "रीसेट में",
	"cycle_title": "इस हफ़्ते की रैंकिंग",
	"cycle_pill": "4 दिन 12 घंटे बाकी",
	"cycle_pill_live": "%s बाकी",
	"unit_d": "दिन",
	"unit_h": "घं",
	"unit_m": "मि",
	"cycle_note": "हर रैंकिंग 7 दिन की, फिर इनाम बँटते हैं और नई शुरू होती है।",
	"invites_count": "%d इनवाइट",
	"prize_note": "इनाम पहले स्थान पर 10,000 से 100वें पर 50 तक। बीच के स्थानों का बँटवारा मेरा सुझाव है — आपकी मंज़ूरी चाहिए।",
	"you": "(आप)",
	"withdraw_gems": "रत्न निकालें",
	"withdraw_coins": "ग्रीन कॉइन निकालें",
	"withdraw_sub": "असली पैसे में बदलें",
	"balance": "बैलेंस",
	"gems_unit": "रत्न",
	"coins_unit": "ग्रीन कॉइन",
	"min_note": "कम से कम निकासी %s = %s रत्न",
	"min_note_coins": "कम से कम निकासी %s = %s ग्रीन कॉइन",
	"per_invite": "हर सफल इनवाइट पर 200 रत्न",
	"ref_reward_label": "प्रति इनवाइट इनाम",
	"ref_reward_note": "जब आपका दोस्त आज के सारे टास्क पूरे कर ले तब गिना जाता है। एक दावत, एक बार।",
	"ref_stage_1": "पहला इनाम",
	"ref_stage_2": "दूसरा इनाम",
	"ref_stage_3": "तीसरा इनाम",
	"ref_stage_note": "दोस्त के लेवल तक पहुँचने पर खुलता है",
	"ref_history_empty": "अभी कोई निमंत्रण नहीं — कोड इस फ़ोन पर बनता है और आपके खाते से जुड़ा नहीं है",
	"ref_history_title": "इनवाइट इतिहास",
	"ref_state_new": "अभी शुरू नहीं किया",
	"ref_state_playing": "अभी खेल रहा है",
	"ref_state_reached": "इनाम तक पहुँचा",
	"ref_earned": "कमाया",
	"ref_state_pending": "इंतज़ार",
	"ref_state_counted": "गिना गया",
	"ref_pending_wait": "%s के आज के टास्क पूरे होने का इंतज़ार",
	"ref_counted_paid": "%s جوهرة اتحسبت",
	"ref_welcome_line": "आपके दोस्त को साइन-अप पर %s रत्न तोहफ़े में मिलते हैं",
	"ref_share_link": "लिंक शेयर करें",
	"ref_code_hint": "लिंक काम न आए तो साइन-अप पर यह कोड लिखें",
	"ref_counted_title": "गिनी गई दावतें",
	"ref_pending_title": "इंतज़ार में दावतें",
	"ref_list_empty": "अभी कोई दावत नहीं - लिंक दोस्तों को भेजें",
	"ref_counts_note": "इंतज़ार वाली दावत कहीं नहीं गिनती: न लीडरबोर्ड में, न दावत टास्क में।",
	"ref_code_field": "दावत कोड (अगर है)",
	"invite_waiting": "आपका दावत कोड सेव है। ऐप खुलने पर इसे जोड़ने की कोशिश होगी।",
	"invite_optional": "वैकल्पिक। कोड न हो तो खाली छोड़कर आगे बढ़ें।",
	"invite_not_found": "यह कोड अभी नहीं मिल रहा। अगर सही है, तो हम इसे अपने आप जोड़ देंगे।",
	"invite_bad_format": "यह कोड सही नहीं लग रहा। अक्षर और अंक फिर से देखें।",
	"invite_done": "आपकी दावत आपके खाते से जुड़ गई।",
	"ref_history_note": "हर इनवाइट अलग गिना जाता है। इनाम चरणों में खुलते हैं।",
	"coins_free_note": "जितनी रकम निकालनी है वह लिखें। कम से कम 6 EGP (600 रत्न)।",
	"coins_amount_label": "रकम (EGP)",
	"coins_floor_note": "कम से कम %s (600 रत्न)",
	"once_50": "50 EGP एक बार निकालें",
	"method_phone": "वॉलेट फ़ोन नंबर",
	"method_name": "प्राप्तकर्ता का नाम",
	"rail_bank": "स्थानीय बैंक ट्रांसफ़र",
	"method_iban": "IBAN / खाता संख्या",
	"method_holder": "खाताधारक का नाम",
	"method_addr": "USDT पता (BEP20)",
	"route_binance": "Binance - USDT (BEP20)",
	"lv_range": "%s - %s / %s लेवल",
	"lv_note": "पेज एक बार में 25 लेवल लोड करता है ताकि हज़ारों लेवल पर भी तेज़ रहे।",
	"amount_title": "कितना निकालना है",
	"all": "सब",
	"method_title": "निकासी का तरीका",
	"method_pending": "बाद में तय होगा",
	"request_btn": "निकासी का अनुरोध",
	"hold_pending": "निकासी का अनुरोध लंबित है। निपटान तक बैलेंस लॉक है",
	"hold_cancel": "अनुरोध रद्द करें",
	"hold_cancelled": "अनुरोध रद्द किया गया",
	"claim_open": "तुम्हारी एक निकासी अभी खुली है। पहले उसे रद्द करो।",
	"act_rule": "शर्त: यहाँ से हर दिन %d विज्ञापन, %s तक।",
	"act_progress": "पूरा: %d / %s।",
	"act_today": "आज: %d में से %d विज्ञापन।",
	"act_watch": "विज्ञापन देखें",
	"act_ad_unavailable": "विज्ञापन अभी उपलब्ध नहीं है।",
	"act_ready": "शर्त पूरी हुई।",
	"tamper_title": "यह आधिकारिक बिल्ड नहीं है",
	"tamper_body": "यह ऐप बनने के बाद बदला गया है। अपना खाता और बैलेंस सुरक्षित रखने के लिए आधिकारिक संस्करण डाउनलोड करें।",
	"tamper_download": "आधिकारिक संस्करण डाउनलोड करें",
	"req_details": "पहले भुगतान विवरण भरें",
	"below_min": "आपका बैलेंस कम से कम निकासी से कम है",
	"coins_fixed_note": "सिर्फ़ तय रकम: 6, 12 और 30 EGP, साथ में पूरा बैलेंस।",
	"once_note": "प्रति खाता एक बार",
	"once_badge": "एक बार",
	"code_title": "आपका इनवाइट कोड",
	"copy": "कॉपी",
	"share_code": "कोड शेयर करें",
	"invite_reward_note": "3 इनवाइट पर 500 रत्न",
	"invite_list_title": "आपके इनवाइट",
	"status_joined": "जुड़ गया",
	"status_pending": "बाकी",
	"invite_rules_title": "सफल इनवाइट क्या है (सुझाव, आपकी मंज़ूरी चाहिए)",
	"rule_1": "आमंत्रित व्यक्ति Google से साइन अप करे",
	"rule_2": "वे पहला लेवल पूरा करें",
	"rule_3": "खाता 24 घंटे सक्रिय रहे",
	"level_now": "मौजूदा लेवल",
	"level_next": "अगला लेवल",
	"level_task_note": "आज का टास्क: 15 लेवल पूरे करें",
	"referrals_note": "रेफ़रल की शर्तें आपके फ़ैसले का इंतज़ार कर रही हैं",
	"levels_note": "गेम खुद अभी बन रहा है। यह पेज सिर्फ़ लेवल का ढाँचा दिखाता है।",
	"settings_title": "सेटिंग्स",
	"language": "भाषा",
	"currency": "मुद्रा",
	"country": "भुगतान देश",
	"country_note": "भुगतान का तरीका आपके देश पर निर्भर है। मुद्रा सिर्फ़ रकम दिखाने का तरीका बदलती है।",
	"settings_note": "डिफ़ॉल्ट फ़ोन की भाषा, देश और मुद्रा। तीनों कभी भी बदल सकते हैं।",
	"fighter_p": "एजिस",
	"fighter_a": "ब्राका",
	"punch": "पंच",
	"jab": "जैब",
	"hook": "हुक",
	"elbow": "कोहनी",
	"block": "ब्लॉक",
	"rematch": "दोबारा",
	"back_home": "होम",
	"you_win": "आप जीते",
	"you_lose": "आप हारे",
	"ko_text": "नॉकआउट",
	"time_text": "समय समाप्त",
	"round_1": "राउंड 1",
	"combo": "कॉम्बो",
	"fight_go": "लड़ो!",
	"fight": "लड़ाई",
	"rates_note": "विनिमय दरें आख़िरी बार %s को अपडेट हुईं। सिर्फ़ दिखाने के लिए; हर रकम मिस्र के पाउंड में सेव है।",
	"demo_badge": "डेमो डेटा",
	"back": "वापस",
	"rate_line": "2,000 रत्न = %s",
	"base_note": "बेस मुद्रा: %s",
	"browser_test": "ऐप के अंदर ब्राउज़र खोलें",
	"channel_missing": "चैनल लिंक अभी सेट नहीं है",
	"browser_unavailable": "इन-ऐप ब्राउज़र सिर्फ़ फ़ोन बिल्ड में चलता है",
},
"zh": {
	"addr_placeholder": "输入你的钱包地址",
	"addr_invalid": "地址无效 - 必须以 0x 开头且共 42 个字符",
	"request_ok": "请求已发送，由后台审核并支付",
	"roster_title": "战士",
	"roster_note": "选择你的战士。属性决定招式的力量与速度。",
	"fight_start": "开战",
	"stat_pow": "力量",
	"stat_speed": "速度",
	"stat_guard": "防御",
	"fighter_mage": "凯萨",
	"fighter_rogue": "维克斯",
	"fighter_hooded": "谢德",
	"role_balanced": "均衡",
	"role_bruiser": "重击手",
	"role_zoning": "远程",
	"role_rush": "突进",
	"role_counter": "反击",
	"tagline": "玩 · 赚 · 提现",
	"create_account": "创建账号",
	"signin_sub": "无需密码，无需登录。一个账号对应一个人，绑定你的 Google 账号和设备。",
	"google_btn": "使用 Google 账号继续",
	"signing_in": "正在登录…",
	"signed_in_as": "已登录为",
	"player_id": "玩家 ID",
	"terms": "继续即表示你同意条款和隐私政策。",
	"one_account_title": "一个账号，一个人",
	"account_title": "账号",
	"maint_title": "正在维护",
	"maint_body": "我们正在修复，请稍后再试。",
	"maint_retry": "重试",
	"net_title": "没有网络",
	"net_body": "游戏照常进行。你赚到的都会存在这里，网络恢复后自动发送。",
	"net_pending": "等待网络",
	"net_none": "没有等待中的项目，全部已发送。",
	"net_retry": "重试",
	"net_still_off": "仍然没有网络",
	"net_sent": "网络已恢复 - 正在发送等待中的奖励",
	"net_strip": "没有网络 - %d 项等待中",
	"net_landed": "奖励已到账",
	"net_spend_refused": "没有网络 - 购买被拒绝。网络恢复后再试。",
	"net_last_balance": "你看到的余额是服务器最后一次发来的数字。",
	"earn_ad": "广告奖励",
	"earn_chest": "进度宝箱",
	"earn_task": "任务奖励",
	"earn_run": "一局奖励",
	"earn_other": "奖励",
	"upg_short": "还差 %d 金币",
	"task_unavailable": "视频暂不可用",
	"task_soon": "即将",
	"upgrades_title": "升级",
	"sort_level": "第 %d 关",
	"sort_score": "分数",
	"sort_win": "过关！",
	"sort_lose": "托盘满了",
	"sort_next": "下一关",
	"sort_again": "再试一次",
	"sort_home": "主页",
	"cat_weapons": "武器",
	"cat_power": "火力",
	"cat_squad": "队伍人数",
	"cat_vehicles": "载具",
	"upg_weapons": "更快的武器",
	"upg_weapons_e": "射速更快：每秒 +2",
	"upg_power": "火力",
	"upg_power_e": "伤害更高：每发 +15",
	"upg_squad": "多一名士兵",
	"upg_squad_e": "开局队伍多一名士兵",
	"upg_vehicles": "载具",
	"upg_vehicles_e": "每局都有一辆装甲车随队",
	"hud_boss": "首领",
	"hud_fire": "射速",
	"hud_dmg": "伤害",
	"hud_rev": "收益",
	"hud_upgrade": "升级",
	"hud_clear": "关卡完成",
	"hud_collect": "领取",
	"hud_paused": "已暂停",
	"hud_resume": "继续",
	"hud_lost": "小队覆没",
	"log_gems_title": "宝石提现",
	"log_coins_title": "绿色币提现",
	"log_section": "提现记录",
	"log_empty": "还没有提现",
	"log_pending": "审核中",
	"log_paid": "已支付",
	"log_declined": "已拒绝",
	"log_receipt": "凭证",
	"log_worth": "价值",
	"hud_end_coins": "+%s 绿色币",
	"hud_end_kills": "%d 击杀",
	"run_giant": "巨人",
	"run_stage": "第 %d / %d 关",
	"ad_title": "广告",
	"ad_stand_body": "真正的广告会在手机上的广告页里打开。这个画面只是占位。",
	"ad_stand_tag": "位置：%s",
	"upg_note": "金币来自游戏中击杀。价格和选项是我的建议，不是你的设计。",
	"upg_owned": "已拥有",
	"upg_buy": "购买",
	"gold_unit": "金币",
	"not_signed_in": "未登录",
	"sign_out": "退出登录",
	"one_account_body": "删除游戏后重新安装，会打开同一个账号和同一个余额。",
	"hero_title": "本周排行榜奖励",
	"hero_sub": "第一名奖励。排行榜每 7 天重置，前 100 名都有奖励。",
	"hero_sub_live": "第一名奖励。赛季结束时前 100 名获得奖金。",
	"home_preview": "预览 — 排行榜和奖金背后还没有服务器",
	"greeting": "你好，",
	"start_play": "开始游戏",
	"tasks": "任务",
	"referrals": "邀请",
	"levels": "关卡",
	"leaderboard": "排行榜",
	"settings": "设置",
	"tasks_title": "任务",
	"tasks_sub": "每天凌晨 12 点后重置",
	"progress_title": "进度条",
	"progress_note": "达到 25、50、75 或 100 时各得 100 宝石。",
	"today_tasks": "今天的任务",
	"start": "开始",
	"claim": "领取",
	"time_left": "剩余时间",
	"done": "已完成",
	"task_ads": "观看 10 个广告",
	"task_levels": "完成 15 个关卡",
	"task_videos20": "观看 20 个视频",
	"task_online": "在线 30 分钟",
	"task_invite": "邀请 3 位好友",
	"task_videos": "观看 15 个视频",
	"task_whatsapp": "加入 WhatsApp 频道",
	"minutes": "分钟",
	"one_time_note": "每个任务只能完成一次，完成后永久消失并锁定。",
	"whatsapp_pending": "WhatsApp 频道任务的奖励还未确定 — 等你决定",
	"board_sub": "前 100 名 — 按星点排名",
	"lb_season": "当前赛季",
	"lb_empty": "榜单上还没有人 - 玩家加入后会显示在这里。",
	"wd_sent": "申请已收到 - 我们会审核并支付。",
	"code_copied": "代码已复制",
	"share_msg": "和我一起玩 Eg Sort，邀请码 %s",
	"lb_not_started": "赛季尚未开始",
	"lb_payout": "奖金结算",
	"lb_col_reward": "奖励",
	"lb_no_prize": "暂无",
	"lb_col_stars": "星点",
	"lb_col_player": "玩家",
	"lb_more": "更多",
	"lb_convert_points": "用积分换星",
	"lb_convert_points_note": "每 100 AP 积分换一颗星",
	"lb_convert_invites": "用邀请换星",
	"lb_convert_invites_note": "固定数量的邀请换一颗星",
	"lb_last_season": "上赛季总收入",
	"lb_reset_by": "重置倒计时",
	"cycle_title": "本周排行榜",
	"cycle_pill": "剩余 4 天 12 小时",
	"cycle_pill_live": "剩余 %s",
	"unit_d": "天",
	"unit_h": "小时",
	"unit_m": "分",
	"cycle_note": "每个排行榜持续 7 天，之后发奖并重新开始。",
	"invites_count": "%d 位邀请",
	"prize_note": "奖励从第一名 10,000 到第 100 名 50。中间名次的分配是我的建议，需要你确认。",
	"you": "（你）",
	"withdraw_gems": "提取宝石",
	"withdraw_coins": "提取绿色币",
	"withdraw_sub": "转换为真实金额",
	"balance": "余额",
	"gems_unit": "宝石",
	"coins_unit": "绿色币",
	"min_note": "最低提现 %s = %s 宝石",
	"min_note_coins": "最低提现 %s = %s 绿色币",
	"per_invite": "每成功邀请一位得 200 宝石",
	"ref_reward_label": "每位邀请奖励",
	"ref_reward_note": "好友完成今天全部任务后才算数。一个邀请只算一次。",
	"ref_stage_1": "第一档奖励",
	"ref_stage_2": "第二档奖励",
	"ref_stage_3": "第三档奖励",
	"ref_stage_note": "好友达到该关卡后解锁",
	"ref_history_empty": "还没有邀请 — 邀请码在这台手机上生成，尚未与账号绑定",
	"ref_history_title": "邀请记录",
	"ref_state_new": "尚未开始",
	"ref_state_playing": "正在玩",
	"ref_state_reached": "已获得奖励",
	"ref_earned": "已获得",
	"ref_state_pending": "待完成",
	"ref_state_counted": "已计入",
	"ref_pending_wait": "等 %s 完成今天的任务",
	"ref_counted_paid": "%s جوهرة اتحسبت",
	"ref_welcome_line": "好友注册时会得到 %s 宝石见面礼",
	"ref_share_link": "分享链接",
	"ref_code_hint": "链接没生效的话，在注册时输入这个邀请码",
	"ref_counted_title": "已计入的邀请",
	"ref_pending_title": "待完成的邀请",
	"ref_list_empty": "还没有邀请 - 把链接发给朋友",
	"ref_counts_note": "待完成的邀请哪里都不算：不算排行榜，也不算邀请任务。",
	"ref_code_field": "邀请码（如果有）",
	"invite_waiting": "邀请码已保存，应用每次打开时会再试一次。",
	"invite_optional": "可选。没有邀请码就留空，直接继续。",
	"invite_not_found": "现在找不到这个邀请码。如果它是对的，我们会自动绑定。",
	"invite_bad_format": "这个邀请码看起来不对。请再检查字母和数字。",
	"invite_done": "邀请已绑定到你的账号。",
	"ref_history_note": "每位邀请单独计算。奖励分档解锁。",
	"coins_free_note": "输入你要提现的金额。最低 6 EGP（600 宝石）。",
	"coins_amount_label": "金额（EGP）",
	"coins_floor_note": "最低 %s（600 宝石）",
	"once_50": "一次性提取 50 EGP",
	"method_phone": "钱包手机号",
	"method_name": "收款人姓名",
	"rail_bank": "本地银行转账",
	"method_iban": "IBAN / 银行账号",
	"method_holder": "账户持有人姓名",
	"method_addr": "USDT 地址（BEP20）",
	"route_binance": "Binance - USDT (BEP20)",
	"lv_range": "第 %s - %s 关，共 %s 关",
	"lv_note": "每次只加载 25 关，即使有上千关也能保持流畅。",
	"amount_title": "你要提现的金额",
	"all": "全部",
	"method_title": "提现方式",
	"method_pending": "稍后确定",
	"request_btn": "申请提现",
	"hold_pending": "有一笔提现待处理，余额在处理完成前锁定",
	"hold_cancel": "取消请求",
	"hold_cancelled": "请求已取消",
	"claim_open": "你已有一笔待处理的提现，请先取消。",
	"act_rule": "条件：在这里每天看 %d 个广告，连续 %s。",
	"act_progress": "已完成：%d / %s。",
	"act_today": "今天：%d / %d 个广告。",
	"act_watch": "看一个广告",
	"act_ad_unavailable": "广告暂时不可用。",
	"act_ready": "条件已满足。",
	"tamper_title": "这不是官方版本",
	"tamper_body": "这个应用在打包之后被改动过。请下载官方版本，保证你的账号和余额安全。",
	"tamper_download": "下载官方版本",
	"req_details": "请先填写收款信息",
	"below_min": "你的余额低于最低提现额",
	"coins_fixed_note": "只能提取固定金额：6、12 和 30 EGP，另加全部余额。",
	"once_note": "每个账号仅一次",
	"once_badge": "一次",
	"code_title": "你的邀请码",
	"copy": "复制",
	"share_code": "分享邀请码",
	"invite_reward_note": "达到 3 位邀请得 500 宝石",
	"invite_list_title": "你的邀请",
	"status_joined": "已加入",
	"status_pending": "待完成",
	"invite_rules_title": "什么算成功邀请（建议，需你确认）",
	"rule_1": "被邀请者用 Google 注册",
	"rule_2": "完成第一个关卡",
	"rule_3": "账号保持活跃 24 小时",
	"level_now": "当前关卡",
	"level_next": "下一关",
	"level_task_note": "今日任务：完成 15 个关卡",
	"referrals_note": "邀请条款还在等你确定",
	"levels_note": "游戏本体还在开发中。此页面只展示关卡结构。",
	"settings_title": "设置",
	"language": "语言",
	"currency": "货币",
	"country": "提现国家",
	"country_note": "提现方式取决于你的国家。货币只改变金额的显示方式。",
	"settings_note": "默认使用手机的语言、国家和货币，三者都可随时更改。",
	"fighter_p": "Aegis",
	"fighter_a": "Brakka",
	"punch": "出拳",
	"jab": "刺拳",
	"hook": "摆拳",
	"elbow": "肘击",
	"block": "格挡",
	"rematch": "再战",
	"back_home": "主页",
	"you_win": "你赢了",
	"you_lose": "你输了",
	"ko_text": "击倒",
	"time_text": "时间到",
	"round_1": "第 1 回合",
	"combo": "连击",
	"fight_go": "开打!",
	"fight": "对战",
	"rates_note": "汇率最后更新于 %s，仅用于显示；所有金额都以埃及镑保存。",
	"demo_badge": "演示数据",
	"back": "返回",
	"rate_line": "2,000 宝石 = %s",
	"base_note": "基准货币：%s",
	"browser_test": "打开应用内浏览器",
	"channel_missing": "频道链接还没有设置",
	"browser_unavailable": "应用内浏览器只在手机版中运行",
},
}

# one ad that actually paid. This is called from the same place the ad coins are
# credited, so an ad that failed to pay cannot count towards a withdrawal.
# Returns true on the ad that makes today a qualifying day, which is the only
# moment worth writing the account: the count changes then and nowhere else.
static func act_count_ad() -> bool:
	var today := today_key()
	if act_day != today:
		# yesterday's ads do not carry over: a new day starts at zero
		act_day = today
		act_day_ads = 0
	act_day_ads += 1
	# a day counts once, when it reaches the threshold. The thirty-first ad does
	# not make a second day.
	if act_day_ads == ACT_ADS_PER_DAY:
		act_days += 1
		return true
	return false

# the days are spent when a withdrawal is actually PAID, not when it is claimed:
# the admin side calls this (or writes the same zero) in the step that pays. A
# claim that is cancelled therefore keeps the days it had earned.
static func act_reset() -> void:
	act_days = 0
	act_day = today_key()
	act_day_ads = 0

# the claim was paid, not cancelled: the days it took are spent, and the account
# is told so by a marker newer than any count this device holds
static func act_paid_reset() -> void:
	act_reset()
	act_reset_at = maxf(act_reset_at, now_unix())

# 30 qualifying days for every 500 pound band, computed rather than typed. The
# edges are the thing to check, and they are checked in a test: 499 is 30, 500 is
# 60, 999 is 60, 1,000 is 90.
static func act_days_needed(egp: float) -> int:
	# read from the config on every call, so a claim submitted under 30 days and
	# paid after he changes it to 20 uses 20, and the days already earned stay
	return maxi(1, withdraw_days_per_band) * (int(floor(maxf(0.0, egp) / ACT_BAND_EGP)) + 1)

# the switch, off means no counter, no ad surface and no line about days
static func condition_on() -> bool:
	return withdraw_condition

static func act_days_left(egp: float) -> int:
	return maxi(0, act_days_needed(egp) - act_days)

static func act_ready(egp: float) -> bool:
	return act_days >= act_days_needed(egp)

# today's count, reset when the day turns over, so the panel can say how many
# more ads make today count
static func act_today_ads() -> int:
	return act_day_ads if act_day == today_key() else 0


# true while a withdrawal claim is open and the balance is locked
# ---- the account's copy of the things that must survive a reinstall ----
# Task progress, the retired list, the chests, the referral code. The local file
# is the working copy; this is the one that comes back after a reinstall, and the
# one that survives clearing app data.
static func progress_json() -> String:
	return JSON.stringify({
		"task_day": task_day,
		"task_done": task_done,
		"task_retired": task_retired,
		"chest_claimed": chest_claimed,
		"referral_code": referral_code,
		"one_time_50_used": one_time_50_used,
		"ads_task_paid": ads_task_paid,
		"online_seconds": online_seconds,
		"online_day": online_day,
		"act_day": act_day,
		"act_day_ads": act_day_ads,
		"act_days": act_days,
		"act_reset_at": int(act_reset_at),
	})

# true when the account had something to say and it was taken. An empty payload
# means the account has no copy yet, which is not a failure: the local file is
# then the truth and gets pushed up.
static func apply_progress(txt: String) -> bool:
	if txt.strip_edges() == "":
		return false
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return false
	var d: Dictionary = parsed
	if d.has("task_day"):
		task_day = str(d["task_day"])
	if d.get("task_done") is Dictionary:
		task_done = d["task_done"]
	if d.get("task_retired") is Array:
		task_retired = d["task_retired"]
	if d.get("chest_claimed") is Dictionary:
		chest_claimed = d["chest_claimed"]
	if d.has("referral_code") and str(d["referral_code"]) != "":
		referral_code = str(d["referral_code"])
	if d.has("one_time_50_used"):
		one_time_50_used = bool(d["one_time_50_used"])
	if d.has("ads_task_paid"):
		ads_task_paid = bool(d["ads_task_paid"])
	# the online counter only comes back if it is today's: yesterday's minutes do
	# not count towards today's task
	if d.has("online_day") and str(d["online_day"]) == today_key():
		if d.has("online_seconds"):
			online_seconds = float(d["online_seconds"])
		online_day = str(d["online_day"])
	# the withdrawal days come back whole: they were earned on days that have
	# already happened. Only today's ad count is tied to today.
	if d.has("act_days"):
		act_days = int(d["act_days"])
	if d.has("act_day"):
		act_day = str(d["act_day"])
	if act_day == today_key() and d.has("act_day_ads"):
		act_day_ads = int(d["act_day_ads"])
	else:
		act_day_ads = 0
	# a payment recorded on the account after this device's copy is authoritative:
	# the days it took are spent, whatever this device still believes
	if d.has("act_reset_at"):
		var srv := float(d["act_reset_at"])
		if srv > act_reset_at:
			act_days = 0
			act_day_ads = 0
			act_reset_at = srv
	save_prefs()
	return true


static func hold_open() -> bool:
	return hold_id != ""


static func t(key: String) -> String:
	var table: Dictionary = S.get(lang, S["en"])
	if table.has(key):
		return str(table[key])
	var en: Dictionary = S["en"]
	return str(en.get(key, key))
