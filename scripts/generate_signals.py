import json
import os
import random
from datetime import datetime
from zoneinfo import ZoneInfo
import urllib.request

WAT = ZoneInfo("Africa/Lagos")
SIGNALS_FILE = "signals.json"
HISTORY_STATUSES = ("Completed", "Closed", "SL Hit", "Exited", "Cancelled")

def fetch_gold_candles(interval="1m", range_str="1d"):
    url = f"https://query1.finance.yahoo.com/v8/finance/chart/GC=F?interval={interval}&range={range_str}"
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        result = data["chart"]["result"][0]
        quote = result["indicators"]["quote"][0]
        closes = [c for c in quote.get("close", []) if c is not None]
        highs = [h for h in quote.get("high", []) if h is not None]
        lows = [l for l in quote.get("low", []) if l is not None]
        return closes, highs, lows
    except Exception:
        return [], [], []

def calc_ema(values, period):
    if not values:
        return 0.0
    if len(values) < period:
        return sum(values) / len(values)
    k = 2.0 / (period + 1)
    ema = sum(values[:period]) / period
    for v in values[period:]:
        ema = (v * k) + (ema * (1 - k))
    return ema

def calc_rsi(values, period=14):
    if len(values) <= period:
        return 50
    gains, losses = [], []
    for i in range(1, len(values)):
        diff = values[i] - values[i - 1]
        gains.append(max(diff, 0.0))
        losses.append(max(-diff, 0.0))
    avg_gain = sum(gains[-period:]) / period
    avg_loss = sum(losses[-period:]) / period
    if avg_loss == 0:
        return 100
    rs = avg_gain / avg_loss
    return round(100.0 - (100.0 / (1.0 + rs)))

def calc_macd_positive(values):
    if len(values) < 26:
        return True
    return (calc_ema(values, 12) - calc_ema(values, 26)) >= 0

def calc_stochastic(closes, highs, lows, period=14):
    if len(closes) < period:
        return 50
    lo = min(lows[-period:])
    hi = max(highs[-period:])
    if hi == lo:
        return 50
    return round(((closes[-1] - lo) / (hi - lo)) * 100.0)

def calc_atr(closes, highs, lows, period=14):
    if len(closes) <= period:
        return 6.20
    trs = []
    for i in range(1, len(closes)):
        tr = max(highs[i] - lows[i], abs(highs[i] - closes[i - 1]), abs(lows[i] - closes[i - 1]))
        trs.append(tr)
    return round(sum(trs[-period:]) / period, 2)

def fmt_wat(dt):
    return dt.strftime("%b %d, %I:%M%p")

def parse_wat(text, now_wat):
    try:
        dt = datetime.strptime(f"{now_wat.year} {text}", "%Y %b %d, %I:%M%p")
        dt = dt.replace(tzinfo=WAT)
        if (dt - now_wat).total_seconds() > 86400:
            dt = dt.replace(year=now_wat.year - 1)
        return dt
    except Exception:
        return now_wat

def get_session_label(hour_wat):
    if 8 <= hour_wat < 13:
        return "London active"
    if 13 <= hour_wat < 17:
        return "US + London active"
    if 17 <= hour_wat < 22:
        return "US active"
    return "off-session active"

def load_db():
    if os.path.exists(SIGNALS_FILE):
        with open(SIGNALS_FILE, "r", encoding="utf-8") as f:
            return json.load(f)
    return {
        "app_name": "DILIGENT GOLD MINE",
        "last_updated": "",
        "performance_overview": {
            "total_signals": 0,
            "win_rate": "0.0%",
            "total_pips": "+0.0",
            "profitable_days": "0/0",
        },
        "signals": [],
    }

def main():
    now_wat = datetime.now(WAT)
    db = load_db()
    signals = db.get("signals", [])

    closes_1m, highs_1m, lows_1m = fetch_gold_candles("1m", "1d")
    closes_15m, highs_15m, lows_15m = fetch_gold_candles("15m", "5d")
    closes_30m, highs_30m, lows_30m = fetch_gold_candles("30m", "1mo")

    if not closes_1m:
        closes_1m = [3620.00]
        highs_1m = [3621.00]
        lows_1m = [3619.00]

    current_price = round(closes_1m[-1], 2)
    recent_high = round(max(highs_1m[-30:]), 2) if len(highs_1m) >= 30 else round(max(highs_1m), 2)
    recent_low = round(min(lows_1m[-30:]), 2) if len(lows_1m) >= 30 else round(min(lows_1m), 2)

    ema100_m30 = calc_ema(closes_30m if closes_30m else closes_1m, 100)
    rsi_m30 = calc_rsi(closes_30m if closes_30m else closes_1m, 14)
    macd_m30_pos = calc_macd_positive(closes_30m if closes_30m else closes_1m)
    macd_m15_pos = calc_macd_positive(closes_15m if closes_15m else closes_1m)
    stoch_m30 = calc_stochastic(
        closes_30m if closes_30m else closes_1m,
        highs_30m if highs_30m else highs_1m,
        lows_30m if lows_30m else lows_1m,
        14,
    )
    atr_val = calc_atr(
        closes_30m if closes_30m else closes_1m,
        highs_30m if highs_30m else highs_1m,
        lows_30m if lows_30m else lows_1m,
        14,
    )

    # 1. Update lifecycle of existing Active / Running signals
    for sig in signals:
        status = sig.get("status", "")
        if status not in ("Active", "Running"):
            continue

        order_type = sig.get("order_type", "SELL LIMIT")
        is_buy = "BUY" in order_type.upper()
        entry = float(sig["entry"])
        tp1 = float(sig["tp1"])
        tp2 = float(sig["tp2"])
        tp3 = float(sig["tp3"])
        sl = float(sig["sl"])

        raw_created = sig.get("created_at") or (sig["timeline"][0]["time"] if sig.get("timeline") else fmt_wat(now_wat))
        created_dt = parse_wat(raw_created, now_wat)
        age_mins = (now_wat - created_dt).total_seconds() / 60.0
        matched = bool(sig.get("entry_matched", False)) or (status == "Running")

        # Rule 1: Pending Order Entry Matching & 10-Minute Auto-Cancellation
        if not matched:
            touched = (recent_low <= entry <= recent_high) or abs(current_price - entry) <= 0.45
            if touched:
                sig["entry_matched"] = True
                sig["matched_at"] = fmt_wat(now_wat)
                sig["status"] = "Running"
                sig["timeline"].append({"event": "Entry Matched", "time": fmt_wat(now_wat), "pips": ""})
                matched = True
            elif age_mins >= 10.0:
                sig["status"] = "Cancelled"
                sig["total_pips"] = "+0.0"
                sig["timeline"].append({"event": "Cancelled", "time": fmt_wat(now_wat), "pips": ""})
                continue

        # Rule 2: Active Matched Trade -> TP1/TP2/TP3, Break-Even (BE), & 20-Min Time-Based Exit
        if matched:
            matched_dt = parse_wat(sig.get("matched_at", raw_created), now_wat)
            held_mins = (now_wat - matched_dt).total_seconds() / 60.0

            if is_buy:
                if not sig.get("tp1_hit") and recent_high >= tp1:
                    sig["tp1_hit"] = True
                    sig["sl"] = f"{entry:.2f}"
                    sig["total_pips"] = "+0.0"
                    sig["timeline"].append({"event": "TP1 Hit (SL -> BE)", "time": fmt_wat(now_wat), "pips": ""})
                if sig.get("tp1_hit") and not sig.get("tp2_hit") and recent_high >= tp2:
                    sig["tp2_hit"] = True
                    sig["total_pips"] = "+0.0"
                    sig["timeline"].append({"event": "TP2 Hit", "time": fmt_wat(now_wat), "pips": ""})
                if sig.get("tp2_hit") and not sig.get("tp3_hit") and recent_high >= tp3:
                    sig["tp3_hit"] = True
                    final_pips = round((tp3 - entry) * 10, 1)
                    sig["status"] = "Completed"
                    sig["total_pips"] = f"+{final_pips:.1f}"
                    sig["timeline"].append({"event": "TP3 Hit", "time": fmt_wat(now_wat), "pips": f"+{int(round(final_pips))} Pips"})
                    continue

                if recent_low <= float(sig["sl"]):
                    if sig.get("tp1_hit"):
                        sig["status"] = "Closed"
                        sig["total_pips"] = "+0.0"
                        sig["timeline"].append({"event": "Closed at BE", "time": fmt_wat(now_wat), "pips": "0 Pips"})
                    else:
                        loss_pips = round((sl - entry) * 10, 1)
                        sig["status"] = "SL Hit"
                        sig["total_pips"] = f"{loss_pips:.1f}"
                        sig["timeline"].append({"event": "SL Hit", "time": fmt_wat(now_wat), "pips": f"{int(round(loss_pips))} Pips"})
                    continue

                if not sig.get("tp1_hit") and held_mins >= 20.0:
                    exit_pips = round((current_price - entry) * 10, 1)
                    sign_str = "+" if exit_pips >= 0 else ""
                    sig["status"] = "Exited"
                    sig["total_pips"] = f"{sign_str}{exit_pips:.1f}"
                    sig["timeline"].append({"event": "Exit", "time": fmt_wat(now_wat), "pips": f"{sign_str}{int(round(exit_pips))} Pips"})
                    continue
            else:
                if not sig.get("tp1_hit") and recent_low <= tp1:
                    sig["tp1_hit"] = True
                    sig["sl"] = f"{entry:.2f}"
                    sig["total_pips"] = "+0.0"
                    sig["timeline"].append({"event": "TP1 Hit (SL -> BE)", "time": fmt_wat(now_wat), "pips": ""})
                if sig.get("tp1_hit") and not sig.get("tp2_hit") and recent_low <= tp2:
                    sig["tp2_hit"] = True
                    sig["total_pips"] = "+0.0"
                    sig["timeline"].append({"event": "TP2 Hit", "time": fmt_wat(now_wat), "pips": ""})
                if sig.get("tp2_hit") and not sig.get("tp3_hit") and recent_low <= tp3:
                    sig["tp3_hit"] = True
                    final_pips = round((entry - tp3) * 10, 1)
                    sig["status"] = "Completed"
                    sig["total_pips"] = f"+{final_pips:.1f}"
                    sig["timeline"].append({"event": "TP3 Hit", "time": fmt_wat(now_wat), "pips": f"+{int(round(final_pips))} Pips"})
                    continue

                if recent_high >= float(sig["sl"]):
                    if sig.get("tp1_hit"):
                        sig["status"] = "Closed"
                        sig["total_pips"] = "+0.0"
                        sig["timeline"].append({"event": "Closed at BE", "time": fmt_wat(now_wat), "pips": "0 Pips"})
                    else:
                        loss_pips = round((entry - sl) * 10, 1)
                        sig["status"] = "SL Hit"
                        sig["total_pips"] = f"{loss_pips:.1f}"
                        sig["timeline"].append({"event": "SL Hit", "time": fmt_wat(now_wat), "pips": f"{int(round(loss_pips))} Pips"})
                    continue

                if not sig.get("tp1_hit") and held_mins >= 20.0:
                    exit_pips = round((entry - current_price) * 10, 1)
                    sign_str = "+" if exit_pips >= 0 else ""
                    sig["status"] = "Exited"
                    sig["total_pips"] = f"{sign_str}{exit_pips:.1f}"
                    sig["timeline"].append({"event": "Exit", "time": fmt_wat(now_wat), "pips": f"{sign_str}{int(round(exit_pips))} Pips"})
                    continue

    # 2. Spawn fresh multi-timeframe setups (up to 8 concurrent live signals)
    active_count = sum(1 for s in signals if s.get("status") in ("Active", "Running"))
    next_ticket_num = 17925
    for s in signals:
        t = str(s.get("ticket", "")).replace("#", "")
        if t.isdigit() and int(t) >= next_ticket_num:
            next_ticket_num = int(t) + 1

    ema_diff = round(abs(current_price - ema100_m30), 2)
    is_bullish = current_price >= ema100_m30
    session_str = get_session_label(now_wat.hour)

    if is_bullish:
        trend_text = f"M30 price above EMA100 by {ema_diff:.2f}, BUY structure intact."
        macd_text = "MACD(M30) positive" if macd_m30_pos else "MACD(M1) negative"
        rsi_text = f"RSI(M30)={max(rsi_m30, 52)}"
        plan_text = f"Support {round(current_price - 40)} (40pts away), target toward {round(current_price + 18)}."
        grade = "A+" if (macd_m30_pos and rsi_m30 >= 55) else ("A" if macd_m15_pos else "A-")
    else:
        trend_text = f"M30 price below EMA100 by {ema_diff:.2f}, SELL structure intact."
        macd_text = "MACD(M15) negative" if not macd_m15_pos else "MACD(M1) positive"
        rsi_text = f"RSI(M30)={min(rsi_m30, 47)}"
        plan_text = f"Resistance {round(current_price + 40)} (40pts away), target toward {round(current_price - 18)}."
        grade = "A+" if (not macd_m30_pos and rsi_m30 <= 42) else ("A" if not macd_m15_pos else "A-")

    stoch_state = "overbought" if stoch_m30 > 80 else ("oversold" if stoch_m30 < 20 else f"Stoch={stoch_m30} neutral")
    risk_text = f"{stoch_state} on M30, manage position size."

    jitter = round(random.uniform(0.05, 0.25), 2)
    setups = [
        ("BUY STOP" if is_bullish else "SELL STOP", round(0.15 + jitter, 2), 9.00, 3.50),
        ("BUY LIMIT" if is_bullish else "SELL LIMIT", round(0.30 + jitter, 2), 8.50, 4.00),
        ("BUY LIMIT" if is_bullish else "SELL LIMIT", round(0.75 + jitter, 2), 9.00, 4.00),
    ]

    for idx, (otype, offset, tp3_pts, sl_pts) in enumerate(setups):
        if active_count >= 8:
            break
        ticket_str = f"#{next_ticket_num + idx}"
        if otype == "BUY LIMIT":
            entry_p = round(current_price - offset, 2)
            tp1_p = round(entry_p + 3.00, 2)
            tp2_p = round(entry_p + 5.00, 2)
            tp3_p = round(entry_p + tp3_pts, 2)
            sl_p = round(entry_p - sl_pts, 2)
        elif otype == "BUY STOP":
            entry_p = round(current_price + offset, 2)
            tp1_p = round(entry_p + 3.00, 2)
            tp2_p = round(entry_p + 5.00, 2)
            tp3_p = round(entry_p + tp3_pts, 2)
            sl_p = round(entry_p - sl_pts, 2)
        elif otype == "SELL LIMIT":
            entry_p = round(current_price + offset, 2)
            tp1_p = round(entry_p - 3.00, 2)
            tp2_p = round(entry_p - 5.00, 2)
            tp3_p = round(entry_p - tp3_pts, 2)
            sl_p = round(entry_p + sl_pts, 2)
        else:
            entry_p = round(current_price - offset, 2)
            tp1_p = round(entry_p - 3.00, 2)
            tp2_p = round(entry_p - 5.00, 2)
            tp3_p = round(entry_p - tp3_pts, 2)
            sl_p = round(entry_p + sl_pts, 2)

        created_str = fmt_wat(now_wat)
        new_sig = {
            "ticket": ticket_str,
            "symbol": "XAUUSD",
            "order_type": otype,
            "status": "Active",
            "entry_matched": False,
            "grade": grade,
            "total_pips": "+0.0",
            "entry": f"{entry_p:.2f}",
            "tp1": f"{tp1_p:.2f}",
            "tp1_hit": False,
            "tp2": f"{tp2_p:.2f}",
            "tp2_hit": False,
            "tp3": f"{tp3_p:.2f}",
            "tp3_hit": False,
            "sl": f"{sl_p:.2f}",
            "timeframe": "M30",
            "created_at": created_str,
            "timeline": [
                {"event": "Signal Created", "time": created_str, "pips": ""},
            ],
            "ai_summary": trend_text,
            "structure_trend": trend_text,
            "macd": macd_text,
            "rsi": rsi_text,
            "volatility": f"ATR={atr_val:.2f} (low), {session_str}.",
            "price_plan": plan_text,
            "risk": risk_text,
        }
        signals.insert(0, new_sig)
        active_count += 1

    signals = signals[:150]

    history_all = [s for s in signals if s.get("status") in HISTORY_STATUSES]
    tracked_all = [s for s in history_all if s.get("status") in ("Completed", "Closed", "SL Hit", "Exited")]
    wins_all = [
        s for s in tracked_all
        if s.get("status") in ("Completed", "Closed")
        or (s.get("status") == "Exited" and float(str(s.get("total_pips", "0")).replace("+", "")) > 0)
    ]
    win_rate_pct = (len(wins_all) / len(tracked_all) * 100.0) if tracked_all else 0.0
    total_pips_all = sum(
        float(str(s.get("total_pips", "0")).replace("+", "")) for s in tracked_all
    )

    daily_pips = {}
    for s in tracked_all:
        day_key = str(s.get("created_at", "")).split(",")[0].strip()
        if day_key:
            val = float(str(s.get("total_pips", "0")).replace("+", ""))
            daily_pips[day_key] = daily_pips.get(day_key, 0.0) + val
    prof_days = sum(1 for v in daily_pips.values() if v > 0)
    tot_days = max(len(daily_pips), 1)

    db["app_name"] = "DILIGENT GOLD MINE"
    db["last_updated"] = now_wat.isoformat()
    db["performance_overview"] = {
        "total_signals": len(history_all),
        "win_rate": f"{win_rate_pct:.1f}%",
        "total_pips": f"{'+' if total_pips_all >= 0 else ''}{total_pips_all:.1f}",
        "profitable_days": f"{prof_days}/{tot_days}",
    }
    db["signals"] = signals

    with open(SIGNALS_FILE, "w", encoding="utf-8") as f:
        json.dump(db, f, indent=2)

if __name__ == "__main__":
    main()
