#!/usr/bin/env python3
"""
Calculator backend for the QuickShell launcher.
Handles: math expressions, unit conversion, currency conversion, date/time.

Usage: calc.py <expression>
Output: JSON { result, type, formatted, copyable }
"""
import sys, json, math, re, datetime

# ── Unit conversion table (factor to multiply FROM -> TO) ─────────────────────
_UC = {
    # Length
    ("km","mi"):0.621371,("mi","km"):1.60934,
    ("km","m"):1000,("m","km"):0.001,
    ("m","cm"):100,("cm","m"):0.01,
    ("m","mm"):1000,("mm","m"):0.001,
    ("m","ft"):3.28084,("ft","m"):0.3048,
    ("m","in"):39.3701,("in","m"):0.0254,
    ("ft","in"):12,("in","ft"):1/12,
    ("km","ft"):3280.84,("ft","km"):1/3280.84,
    ("mi","m"):1609.34,("m","mi"):1/1609.34,
    ("mi","ft"):5280,("ft","mi"):1/5280,
    ("cm","in"):0.393701,("in","cm"):2.54,
    ("mm","in"):0.0393701,("in","mm"):25.4,
    # Mass
    ("kg","lb"):2.20462,("lb","kg"):0.453592,
    ("kg","g"):1000,("g","kg"):0.001,
    ("kg","oz"):35.274,("oz","kg"):0.0283495,
    ("g","oz"):0.035274,("oz","g"):28.3495,
    ("lb","oz"):16,("oz","lb"):0.0625,
    ("t","kg"):1000,("kg","t"):0.001,
    ("t","lb"):2204.62,("lb","t"):1/2204.62,
    ("st","lb"):14,("lb","st"):1/14,
    ("st","kg"):6.35029,("kg","st"):1/6.35029,
    # Volume
    ("l","ml"):1000,("ml","l"):0.001,
    ("l","gal"):0.264172,("gal","l"):3.78541,
    ("l","floz"):33.814,("floz","l"):0.0295735,
    ("l","qt"):1.05669,("qt","l"):0.946353,
    ("l","pt"):2.11338,("pt","l"):0.473176,
    ("l","cup"):4.22675,("cup","l"):0.236588,
    ("gal","qt"):4,("qt","gal"):0.25,
    ("gal","pt"):8,("pt","gal"):0.125,
    ("gal","floz"):128,("floz","gal"):1/128,
    ("ml","tsp"):0.202884,("tsp","ml"):4.92892,
    ("ml","tbsp"):0.067628,("tbsp","ml"):14.7868,
    ("tsp","tbsp"):1/3,("tbsp","tsp"):3,
    # Speed
    ("mph","kph"):1.60934,("kph","mph"):0.621371,
    ("ms","kph"):3.6,("kph","ms"):1/3.6,
    ("ms","mph"):2.23694,("mph","ms"):0.44704,
    ("knot","kph"):1.852,("kph","knot"):1/1.852,
    ("knot","mph"):1.15078,("mph","knot"):1/1.15078,
    # Area
    ("m2","ft2"):10.7639,("ft2","m2"):0.092903,
    ("m2","in2"):1550,("in2","m2"):1/1550,
    ("km2","mi2"):0.386102,("mi2","km2"):2.58999,
    ("ha","m2"):10000,("m2","ha"):0.0001,
    ("ha","acre"):2.47105,("acre","ha"):0.404686,
    ("acre","ft2"):43560,("ft2","acre"):1/43560,
    # Data
    ("b","kb"):1/1024,("kb","b"):1024,
    ("kb","mb"):1/1024,("mb","kb"):1024,
    ("mb","gb"):1/1024,("gb","mb"):1024,
    ("gb","tb"):1/1024,("tb","gb"):1024,
    ("tb","pb"):1/1024,("pb","tb"):1024,
    ("b","mb"):1/(1024**2),("mb","b"):1024**2,
    ("b","gb"):1/(1024**3),("gb","b"):1024**3,
    # Time
    ("s","ms"):1000,("ms","s"):0.001,
    ("min","s"):60,("s","min"):1/60,
    ("h","min"):60,("min","h"):1/60,
    ("h","s"):3600,("s","h"):1/3600,
    ("day","h"):24,("h","day"):1/24,
    ("day","min"):1440,("min","day"):1/1440,
    ("week","day"):7,("day","week"):1/7,
    ("month","day"):30.4375,("day","month"):1/30.4375,
    ("year","day"):365.25,("day","year"):1/365.25,
    ("year","month"):12,("month","year"):1/12,
    # Energy
    ("j","kj"):0.001,("kj","j"):1000,
    ("j","cal"):0.239006,("cal","j"):4.18400,
    ("j","kcal"):0.000239006,("kcal","j"):4184,
    ("kj","kcal"):0.239006,("kcal","kj"):4.184,
    ("j","wh"):1/3600,("wh","j"):3600,
    ("kwh","j"):3600000,("j","kwh"):1/3600000,
    ("kwh","wh"):1000,("wh","kwh"):0.001,
    # Pressure
    ("pa","kpa"):0.001,("kpa","pa"):1000,
    ("kpa","mpa"):0.001,("mpa","kpa"):1000,
    ("pa","bar"):1e-5,("bar","pa"):1e5,
    ("bar","psi"):14.5038,("psi","bar"):0.0689476,
    ("atm","pa"):101325,("pa","atm"):1/101325,
    ("atm","bar"):1.01325,("bar","atm"):1/1.01325,
    ("atm","psi"):14.696,("psi","atm"):1/14.696,
}

# Alias → canonical unit key
_ALIAS = {
    "kilometer":"km","kilometers":"km","kilometre":"km","kilometres":"km",
    "meter":"m","meters":"m","metre":"m","metres":"m",
    "centimeter":"cm","centimeters":"cm","centimetre":"cm","centimetres":"cm",
    "millimeter":"mm","millimeters":"mm","millimetre":"mm","millimetres":"mm",
    "mile":"mi","miles":"mi",
    "foot":"ft","feet":"ft",
    "inch":"in","inches":"in",
    "pound":"lb","pounds":"lb","lbs":"lb",
    "kilogram":"kg","kilograms":"kg","kilo":"kg","kilos":"kg",
    "gram":"g","grams":"g",
    "ounce":"oz","ounces":"oz",
    "tonne":"t","ton":"t","tons":"t","tonnes":"t","metric ton":"t",
    "stone":"st","stones":"st",
    "liter":"l","liters":"l","litre":"l","litres":"l",
    "milliliter":"ml","milliliters":"ml","millilitre":"ml","millilitres":"ml",
    "gallon":"gal","gallons":"gal","us gallon":"gal",
    "quart":"qt","quarts":"qt",
    "pint":"pt","pints":"pt",
    "fluid ounce":"floz","fluid ounces":"floz","fl oz":"floz",
    "teaspoon":"tsp","teaspoons":"tsp",
    "tablespoon":"tbsp","tablespoons":"tbsp",
    "hour":"h","hours":"h","hr":"h","hrs":"h",
    "minute":"min","minutes":"min","mins":"min",
    "second":"s","seconds":"s","sec":"s","secs":"s",
    "millisecond":"ms","milliseconds":"ms",
    "day":"day","days":"day",
    "week":"week","weeks":"week",
    "month":"month","months":"month",
    "year":"year","years":"year",
    "gigabyte":"gb","gigabytes":"gb","gib":"gb",
    "megabyte":"mb","megabytes":"mb","mib":"mb",
    "terabyte":"tb","terabytes":"tb","tib":"tb",
    "kilobyte":"kb","kilobytes":"kb","kib":"kb",
    "byte":"b","bytes":"b",
    "petabyte":"pb","petabytes":"pb",
    "km/h":"kph","kmh":"kph","kilometers per hour":"kph","kilometres per hour":"kph",
    "miles per hour":"mph","mi/h":"mph",
    "m/s":"ms","meters per second":"ms","metres per second":"ms",
    "knots":"knot","knot":"knot",
    "hectare":"ha","hectares":"ha",
    "acre":"acre","acres":"acre",
    "square meter":"m2","square meters":"m2","square metre":"m2","m²":"m2",
    "square foot":"ft2","square feet":"ft2","ft²":"ft2",
    "square kilometer":"km2","square mile":"mi2",
    "joule":"j","joules":"j",
    "kilojoule":"kj","kilojoules":"kj",
    "calorie":"cal","calories":"cal",
    "kilocalorie":"kcal","kilocalories":"kcal","kcal":"kcal",
    "watt hour":"wh","watt-hour":"wh","watt hours":"wh",
    "kilowatt hour":"kwh","kilowatt-hour":"kwh","kwh":"kwh",
    "pascal":"pa","pascals":"pa",
    "kilopascal":"kpa","kilopascals":"kpa",
    "megapascal":"mpa",
    "atmosphere":"atm","atmospheres":"atm",
    "psi":"psi","pounds per square inch":"psi",
}

def _norm_unit(u):
    u = u.lower().strip()
    return _ALIAS.get(u, u)

# ── Currency (offline rates vs USD) ──────────────────────────────────────────
_FX = {
    "USD":1,"EUR":0.92,"GBP":0.79,"JPY":151,"CAD":1.36,"AUD":1.53,
    "CHF":0.89,"CNY":7.24,"INR":83.5,"MXN":17.2,"BRL":4.97,"KRW":1340,
    "SGD":1.34,"NOK":10.7,"SEK":10.5,"DKK":6.88,"NZD":1.64,"ZAR":18.7,
    "HKD":7.82,"TRY":32,"PLN":4.02,"THB":35.7,"IDR":15600,"HUF":360,
    "CZK":23,"ILS":3.71,"AED":3.67,"SAR":3.75,"MYR":4.72,"PHP":56.5,
    "RON":4.58,"COP":3900,"PKR":278,"VND":24600,"BDT":110,"EGP":30.9,
    "NGN":1550,"KES":130,"UAH":38,"TWD":31.8,"QAR":3.64,"KWD":0.308,
    "BTC":0.000016,"ETH":0.00035,
}
_SYM = {"$":"USD","€":"EUR","£":"GBP","¥":"JPY","₹":"INR","₩":"KRW","₣":"CHF",
        "R$":"BRL","₺":"TRY","₴":"UAH","฿":"THB","₫":"VND","₱":"PHP"}

def _try_currency(expr):
    m = re.match(
        r'^([\d,]+(?:\.\d+)?)\s*([A-Za-z]{2,4}|[$€£¥₹₩₣฿₴₺₫₱])\s+(?:to|in)\s+([A-Za-z]{2,4}|[$€£¥₹₩₣฿₴₺₫₱])$',
        expr.strip(), re.I)
    if not m: return None
    val = float(m.group(1).replace(",",""))
    fc  = _SYM.get(m.group(2), m.group(2).upper())
    tc  = _SYM.get(m.group(3), m.group(3).upper())
    if fc not in _FX or tc not in _FX: return None
    result = val / _FX[fc] * _FX[tc]
    fmt = f"{result:,.4f}" if result < 1000 else f"{result:,.2f}"
    return {"result":f"{fmt} {tc}","type":"currency",
            "formatted":f"{val:,g} {fc} = {fmt} {tc}  (approx)",
            "copyable":fmt.replace(",","")}

# ── Unit conversion ───────────────────────────────────────────────────────────
def _try_unit(expr):
    m = re.match(
        r'^([\d,]+(?:\.\d+)?)\s*([a-zA-Z²³/°Ωµ]+(?:\s+[a-zA-Z]+)*?)\s+(?:to|in|→|->)\s+([a-zA-Z²³/°Ωµ]+(?:\s+[a-zA-Z]+)*)$',
        expr.strip(), re.I)
    if not m: return None
    val   = float(m.group(1).replace(",",""))
    from_ = _norm_unit(m.group(2))
    to_   = _norm_unit(m.group(3))

    # Temperature special-cased
    tc = {("c","f"):lambda v: v*9/5+32, ("f","c"):lambda v:(v-32)*5/9,
          ("c","k"):lambda v: v+273.15, ("k","c"):lambda v:v-273.15,
          ("f","k"):lambda v:(v-32)*5/9+273.15, ("k","f"):lambda v:(v-273.15)*9/5+32,
          ("celsius","fahrenheit"):lambda v:v*9/5+32,
          ("fahrenheit","celsius"):lambda v:(v-32)*5/9}
    fn = tc.get((from_, to_))
    if fn:
        r = fn(val)
        u_map = {"c":"°C","f":"°F","k":"K","celsius":"°C","fahrenheit":"°F"}
        ru = u_map.get(to_, to_.upper())
        fu = u_map.get(from_, from_.upper())
        return {"result":f"{r:.4g} {ru}","type":"unit",
                "formatted":f"{val} {fu} = {r:.4g} {ru}","copyable":f"{r:.4g}"}

    factor = _UC.get((from_, to_))
    if factor is None: return None
    r = val * factor
    rs = f"{r:.6g}"
    return {"result":f"{rs} {to_}","type":"unit",
            "formatted":f"{val} {from_} = {rs} {to_}","copyable":rs}

# ── Date / time ───────────────────────────────────────────────────────────────
_MONTHS = {
    'jan':1,'feb':2,'mar':3,'apr':4,'may':5,'jun':6,'jul':7,'aug':8,
    'sep':9,'sept':9,'oct':10,'nov':11,'dec':12,
    'january':1,'february':2,'march':3,'april':4,'june':6,'july':7,
    'august':8,'september':9,'october':10,'november':11,'december':12,
}

def _parse_date(s, today):
    """Parse a date string: 'today', 'tomorrow', 'YYYY-MM-DD', 'Jan 5', 'January 5 2024',
    '12 Sept 2026' (day-first also accepted)."""
    s = s.strip().lower()
    if s in ('today', 'now'): return today
    if s == 'tomorrow':  return today + datetime.timedelta(days=1)
    if s == 'yesterday': return today - datetime.timedelta(days=1)
    try: return datetime.datetime.strptime(s, '%Y-%m-%d').date()
    except Exception: pass
    m = re.match(r'^([a-z]+)\s+(\d{1,2})(?:[,\s]+(\d{4}))?$', s)
    if m:
        mon, day, yr = _MONTHS.get(m.group(1)), m.group(2), m.group(3)
    else:
        m = re.match(r'^(\d{1,2})\s+([a-z]+)(?:[,\s]+(\d{4}))?$', s)
        mon, day, yr = (_MONTHS.get(m.group(2)), m.group(1), m.group(3)) if m else (None, None, None)
    if mon:
        day, year = int(day), (int(yr) if yr else today.year)
        try:
            d = datetime.date(year, mon, day)
            if not yr and d < today: d = datetime.date(year + 1, mon, day)
            return d
        except Exception: pass
    return None

def _try_datetime(expr):
    now   = datetime.datetime.now()
    today = now.date()

    # today + N days
    m = re.match(r'^today\s*\+\s*(\d+)\s*days?$', expr, re.I)
    if m:
        d = today + datetime.timedelta(days=int(m.group(1)))
        s = d.strftime("%A, %B %-d %Y")
        return {"result":s,"type":"date","formatted":s,"copyable":str(d)}

    # days until YYYY-MM-DD
    m = re.match(r'^days?\s+until\s+(\d{4}-\d{2}-\d{2})$', expr, re.I)
    if m:
        try:
            t = datetime.datetime.strptime(m.group(1),"%Y-%m-%d").date()
            n = (t-today).days
            s = f"{n} days until {t.strftime('%B %-d, %Y')}"
            return {"result":f"{n} days","type":"date","formatted":s,"copyable":str(n)}
        except Exception: pass

    # now + N h/min
    m = re.match(r'^now\s*\+\s*(\d+)\s*(h(?:ours?)?|m(?:in(?:utes?)?)?)$', expr, re.I)
    if m:
        n, u = int(m.group(1)), m.group(2).lower()
        future = now + (datetime.timedelta(hours=n) if u.startswith("h") else datetime.timedelta(minutes=n))
        s = future.strftime("%-I:%M %p, %A %B %-d")
        return {"result":future.strftime("%-I:%M %p"),"type":"date","formatted":s,"copyable":str(future)}

    # "4 hours from now", "30 min from now" — reverse phrasing of "now + N h/min"
    m = re.match(r'^(\d+)\s*(h(?:ours?)?|m(?:in(?:utes?)?)?)\s+from\s+now$', expr, re.I)
    if m:
        n, u = int(m.group(1)), m.group(2).lower()
        future = now + (datetime.timedelta(hours=n) if u.startswith("h") else datetime.timedelta(minutes=n))
        s = future.strftime("%-I:%M %p, %A %B %-d")
        return {"result":future.strftime("%-I:%M %p"),"type":"date","formatted":s,"copyable":str(future)}

    # "4 hours ago", "30 min ago"
    m = re.match(r'^(\d+)\s*(h(?:ours?)?|m(?:in(?:utes?)?)?)\s+ago$', expr, re.I)
    if m:
        n, u = int(m.group(1)), m.group(2).lower()
        past = now - (datetime.timedelta(hours=n) if u.startswith("h") else datetime.timedelta(minutes=n))
        s = past.strftime("%-I:%M %p, %A %B %-d")
        return {"result":past.strftime("%-I:%M %p"),"type":"date","formatted":s,"copyable":str(past)}

    # what day is YYYY-MM-DD (or just the date)
    m = re.match(r'^(?:what\s+day\s+(?:is\s+)?)?(\d{4}-\d{2}-\d{2})$', expr, re.I)
    if m:
        try:
            d = datetime.datetime.strptime(m.group(1),"%Y-%m-%d").date()
            s = d.strftime("%A, %B %-d %Y")
            return {"result":d.strftime("%A"),"type":"date","formatted":s,"copyable":d.strftime("%A")}
        except Exception: pass

    # current time / date
    if re.match(r'^(?:what\s+(?:time|date)\s+is\s+it|time|date\s+today)$', expr, re.I):
        s = now.strftime("%-I:%M %p — %A, %B %-d %Y")
        return {"result":now.strftime("%-I:%M %p"),"type":"date","formatted":s,"copyable":now.strftime("%-I:%M %p")}

    # "today" / "what day is it"
    if re.match(r'^(?:today|what\s+day\s+is\s+(?:it|today)?)$', expr, re.I):
        s = today.strftime("%A, %B %-d %Y")
        return {"result":today.strftime("%A, %B %-d"),"type":"date","formatted":s,"copyable":str(today)}

    # "5 days from today", "3 weeks from now", "10 days from 12 Sept 2026",
    # "2 months from Jan 5" — anchor can be today/now or any parseable date.
    m = re.match(r'^(\d+)\s+(days?|weeks?|months?|years?)\s+from\s+(.+)$', expr, re.I)
    if m:
        anchor = _parse_date(m.group(3), today)
        if anchor:
            n, unit = int(m.group(1)), m.group(2).lower().rstrip('s')
            if unit == 'week':  n *= 7
            elif unit == 'month': n = int(n * 30.4375)
            elif unit == 'year':  n = int(n * 365.25)
            d = anchor + datetime.timedelta(days=n)
            s = d.strftime("%A, %B %-d %Y")
            return {"result":s,"type":"date","formatted":s,"copyable":str(d)}

    # "N days ago"
    m = re.match(r'^(\d+)\s+days?\s+ago$', expr, re.I)
    if m:
        d = today - datetime.timedelta(days=int(m.group(1)))
        s = d.strftime("%A, %B %-d %Y")
        return {"result":s,"type":"date","formatted":s,"copyable":str(d)}

    # "Jan 5 to Feb 23" / "2024-01-05 to 2024-02-23" — days between two dates
    m = re.match(r'^(.+?)\s+to\s+(.+)$', expr, re.I)
    if m:
        d1 = _parse_date(m.group(1).strip(), today)
        d2 = _parse_date(m.group(2).strip(), today)
        if d1 and d2:
            delta = (d2 - d1).days
            if delta < 0:
                label = (str(abs(delta)) + " days  ("
                         + d2.strftime('%b %-d') + " is before " + d1.strftime('%b %-d') + ")")
            else:
                label = (d1.strftime('%b %-d, %Y') + " → " + d2.strftime('%b %-d, %Y')
                         + "  =  " + str(abs(delta)) + " days")
            return {"result":str(abs(delta)) + " days","type":"date","formatted":label,
                    "copyable":str(abs(delta))}

    return None

# ── Math ──────────────────────────────────────────────────────────────────────
_SAFE = {n: getattr(math, n) for n in dir(math) if not n.startswith("_")}
_SAFE.update({"abs":abs,"round":round,"min":min,"max":max,"sum":sum,"pow":pow,
              "pi":math.pi,"e":math.e,"tau":math.tau,"inf":math.inf})

def _try_math(raw):
    e = raw.strip()
    e = re.sub(r'\bx\b', '*', e)            # x → *
    e = re.sub(r'(\d+)!', r'factorial(\1)', e)  # n! → factorial(n)
    e = re.sub(r'\^', '**', e)              # ^ → **
    e = re.sub(r'√(\w+)', r'sqrt(\1)', e)   # √n → sqrt(n)
    e = re.sub(r'(\d)\s*\(', r'\1*(', e)   # 2(3) → 2*(3)
    try:
        result = eval(e, {"__builtins__": {}}, _SAFE)  # noqa: S307
        if isinstance(result, float):
            if result.is_integer() and abs(result) < 1e15:
                fmt = str(int(result))
            else:
                fmt = f"{result:.10g}"
        elif isinstance(result, int):
            fmt = f"{result:,}" if abs(result) > 9999 else str(result)
        else:
            fmt = str(result)
        return {"result":fmt,"type":"number","formatted":f"{raw} = {fmt}","copyable":fmt.replace(",","")}
    except ZeroDivisionError:
        return {"result":"Division by zero","type":"error","formatted":"Division by zero","copyable":""}
    except Exception as ex:
        return {"result":str(ex),"type":"error","formatted":str(ex),"copyable":""}

# ── Examples for the launcher's calculator categories (their names match calcCats in LauncherState.qml) ──
def examples():
    today = datetime.date.today()
    xmas = datetime.date(today.year + (today > datetime.date(today.year, 12, 25)), 12, 25)
    groups = {
        "Math":  ["sqrt(144) + 2^5", "(3 + 4) * 12", "5!", "sin(pi / 2)"],
        "Units": ["5 km to mi", "72 f to c", "2 gb to mb", "60 mph to kph"],
        "Money": ["100 usd to inr", "50 eur to usd", "1000 inr to usd", "20 gbp to cad"],
        "Dates": [f"days until {xmas}", "3 weeks from today", "Jan 5 to Feb 23", f"what day is {today.year + 1}-01-01"],
        "Time":  ["now + 4 h", "45 min from now", "30 min ago", "time"],
    }
    out = {}
    for name, exprs in groups.items():
        out[name] = []
        for e in exprs:
            r = evaluate(e)
            if r["type"] == "error": continue
            shown = r["result"] + (" (approx)" if r["type"] == "currency" else "")     # the rates above are typed in
            out[name].append({"expr": e, "result": shown, "type": r["type"]})
    return out

# ── Main ──────────────────────────────────────────────────────────────────────
def evaluate(expr):
    for fn in (_try_currency, _try_unit, _try_datetime, _try_math):
        r = fn(expr)
        if r: return r
    return {"result":"","type":"error","formatted":"","copyable":""}

if __name__ == "__main__":
    expr = " ".join(sys.argv[1:]).strip() if len(sys.argv) > 1 else ""
    if expr == "--examples":
        print(json.dumps(examples()))
    elif not expr:
        print(json.dumps({"result":"","type":"error","formatted":"","copyable":""}))
    else:
        try:
            print(json.dumps(evaluate(expr)))
        except Exception as ex:
            print(json.dumps({"result":str(ex),"type":"error","formatted":str(ex),"copyable":""}))
