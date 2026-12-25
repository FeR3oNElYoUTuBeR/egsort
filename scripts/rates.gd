class_name Rates
extends RefCounted

# ==============================================================
#  ONE place for exchange rates. Nothing else stores a rate.
#  The display layer reads from here only.
#
#  An admin panel (planned, NOT built) will write into this file's
#  data: set_rate() / replace_all() are the seams it will use, and
#  later a signed JSON payload loaded at startup. Until then the
#  numbers below are a snapshot and are marked with AS_OF.
# ==============================================================

const BASE := "EGP"

# units of one currency per 1 EGP
static var TABLE := {
	"EGP": 1.0, "SAR": 0.074477, "AED": 0.072938, "KWD": 0.006136, "QAR": 0.072292,
	"BHD": 0.007468, "OMR": 0.007636, "JOD": 0.014081, "LBP": 1777.512271,
	"IQD": 26.137432, "LYD": 0.126212, "TND": 0.057731, "DZD": 2.652582,
	"MAD": 0.184431, "SDG": 9.132729, "YER": 4.71204, "SYP": 2.42302,
	"USD": 0.01986, "INR": 1.899701, "CNY": 0.133776, "TRY": 0.957884,
	"ILS": 0.059389, "MRU": 0.799863, "SOS": 11.390352, "DJF": 3.529623,
	"KMF": 8.414258,
}

const CURRENCIES := [
	"EGP", "SAR", "AED", "KWD", "QAR", "BHD", "OMR", "JOD", "LBP",
	"IQD", "LYD", "TND", "DZD", "MAD", "SDG", "YER", "SYP", "USD", "INR",
	"CNY", "TRY", "ILS", "MRU", "SOS", "DJF", "KMF",
]

# The provider's own data date, not the day the pull happened.
# open.er-api.com (free tier) reported "Mon, 31 Aug 2026" when pulled on
# 14 Dec 2026 - the free feed is NOT updating daily. This is exactly why the
# live feed has to replace this table before launch.
static var AS_OF := "31 Aug 2026"
# the same date, said the way a player reads a date. A Latin month inside an
# Arabic sentence is the kind of thing that makes a screen look assembled.
static var AS_OF_DAY := 31
static var AS_OF_MONTH := 8
static var AS_OF_YEAR := 2026

const MONTHS := {
	"ar": ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"],
	"en": ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"],
	"tr": ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"],
	"hi": ["जनवरी", "फ़रवरी", "मार्च", "अप्रैल", "मई", "जून", "जुलाई", "अगस्त", "सितंबर", "अक्टूबर", "नवंबर", "दिसंबर"],
	"zh": ["1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月"],
}

static func as_of_text() -> String:
	var names: Array = MONTHS.get(App.lang, MONTHS["en"])
	var m: String = str(names[clampi(AS_OF_MONTH - 1, 0, 11)])
	if App.lang == "zh":
		return "%d年%d月%d日" % [AS_OF_YEAR, AS_OF_MONTH, AS_OF_DAY]
	return "%d %s %d" % [AS_OF_DAY, m, AS_OF_YEAR]

static func rate(currency: String) -> float:
	return float(TABLE.get(currency, 1.0))

static func convert(egp: float, currency: String) -> float:
	return egp * rate(currency)

# ---- seams for the admin panel (not built yet) ----
static func set_rate(currency: String, units_per_egp: float) -> void:
	if units_per_egp > 0.0:
		TABLE[currency] = units_per_egp

static func replace_all(new_table: Dictionary, as_of: String = "") -> void:
	for k in new_table.keys():
		if TABLE.has(k):
			set_rate(str(k), float(new_table[k]))
	if as_of != "":
		AS_OF = as_of
