import json
import os
import urllib.request
from datetime import datetime
from zoneinfo import ZoneInfo

WAT = ZoneInfo("Africa/Lagos")
SIGNALS_FILE = "signals.json"
HISTORY_STATUSES = ("Completed", "Closed", "SL Hit", "Exited", "Cancelled")

def fetch_swissquote_spot():
    try:
        url = "https://forex-data-feed.swissquote.com/public-quotes/bboquotes/instrument/XAU/USD"
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        if isinstance(data, list) and data:
            spreads = data[0].get("spreadProfilePrices", [])
            if spreads:
                bid = float(spreads[0]["bid"])
                ask = float(spreads[0]["ask"])
                mid = (bid + ask) / 2.0
                if mid > 1000.0:
                    return round(mid, 2)
    except Exception:
        pass

    try:
        url = "https://api.gold-api.com/price/XAU"
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        px = float(data.get("price", 0))
        if px > 1000.0:
            return round(px, 2)
    except Exception:
        pass

    return None

def fetch_yahoo_chart(symbol, interval="1m", range_str="1d"):
    url = f"https://query1.finance.yahoo.com/v8/finance/chart/{symbol}?interval={interval}&range={range_str}"
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        result = data["chart"]["result"][0]
        meta_price = result.get("meta", {}).get("regularMarketPrice")
        quote = result["indicators"]["quote"][0]
        closes, highs, lows = [], [], []
        for c, h, l in zip(
            quote.get("close", []), quote.get("high", []), quote.get("low", [])
        ):
            if c is not None and h is not None and l is not None:
                closes.append(float(c))
                highs.append(float(h))
                lows.append(float(l))
        return closes, highs, lows, float(meta_price) if meta_price else None
    except Exception:
        return [], [], [], None

def get_spot_calibrated_data():
    c1, h1, l1, fut_live = fetch_yahoo_chart("GC=F", "1m", "1d")
    c5, h5, l5, _ = fetch_yahoo_chart("GC=F", "5m", "1d")
    c15, h15, l15, _ = fetch_yahoo_chart("GC=F", "15m", "5d")
    c30, h30, l30, _ = fetch_yahoo_chart("GC=F", "30m", "1mo")

    if not c1:
        return None

    spot_live = fetch_swissquote_spot()
    if spot_live is None:
        _, _, _, spot_live = fetch_yahoo_chart("XAUUSD=X", "1m", "1d")

    ref_fut = fut_live if fut_live else c1[-1]
    basis_offset = 0.0
    if spot_live and abs(ref_fut - spot_live) < 80.0:
        basis_offset = ref_fut - spot_live

    def shift(arr):
        return [round(x - basis_offset, 2) for x in arr]

    sc1, sh1, sl1 = shift(c1), shift(h1), shift(l1)
    if spot_live:
        sc1[-1] = round(spot_live, 2)
        sh1[-1] = round(max(sh1[-1], spot_live), 2)
        sl1[-1] = round(min(sl1[-1], spot_live), 2)

    return {
        "c1": sc1, "h1": sh1, "l1": sl1,
        "c5": shift(c5), "h5": shift(h5), "l5": shift(l5),
        "c15": shift(c15), "h15": shift(h15), "l15": shift(l15),
        "c30": shift(c30), "h30": shift(h30), "l30": shift(l30),
        "live_spot": round(spot_live, 2) if spot_live else sc1[-1],
    }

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
    avg_gain = sum(gains[:period]) / period
    avg_loss = sum(losses[:period]) / period
    for i in range(period, len(gains)):
        avg_gain = (avg_gain * (period - 1) + gains[i]) / period
        avg_loss = (avg_loss * (period - 1) + losses[i]) / period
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

def calc_cci(closes, highs, lows, period=20):
    if len(closes) < period:
        return 0.0
    tps = [(highs[i] + lows[i] + closes[i]) / 3.0 for i in range(len(closes))]
    recent = tps[-period:]
    sma = sum(recent) / period
    mean_dev = sum(abs(x - sma) for x in recent) / period
    if mean_dev == 0:
        return 0.0
    return (tps[-1] - sma) / (0.015 * mean_dev)

def calc_atr(closes, highs, lows, period=14):
    if len(closes) <= period:
        return 5.45
    trs = []
    for i in range(1, len(closes)):
        tr = max(
            highs[i] - lows[i],
            abs(highs[i] - closes[i - 1]),
            abs(lows[i] - closes[i - 1]),
        )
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
    return "Asian session"

def load_db():
    if os.path.exists(SIGNALS_FILE):
        with open(SIGNALS_FILE, "r", encoding="utf-8") as f:
            return json.load(f)
    return {
        "app_name": "DILIGENT GOLD MINE",
        "last_updated": "",
        "live_price": 0.0,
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

    market = get_spot_calibrated_data()
    if not market:
        return

    c1, h1, l1 = market["c1"], market["h1"], market["l1"]
    c5, h5, l5 = market["c5"] or c1, market["h5"] or h1, market["l5"] or l1
    c15, h15, l15 = market["c15"] or c1, market["h15"] or h1, market["l15"] or l1
    c30, h30, l30 = market["c30"] or c1, market["h30"] or h1, market["l30"] or l1

    current_price = market["live_spot"]
    window_high = round(max(h1[-6:]), 2)
    window_low = round(min(l1[-6:]), 2)

    ema100_m30 = calc_ema(c30, 100)
    ema100_m15 = calc_ema(c15, 100)
    ema100_m5 = calc_ema(c5, 100)

    macd_m30_pos = calc_macd_positive(c30)
    macd_m15_pos = calc_macd_positive(c15)
    macd_m5_pos = calc_macd_positive(c5)
    macd_m1_pos = calc_macd_positive(c1)

    rsi_m30 = calc_rsi(c30, 14)
    rsi_m15 = calc_rsi(c15, 14)
    rsi_m5 = calc_rsi(c5, 14)
    rsi_m1 = calc_rsi(c1, 14)

    stoch_m30 = calc_stochastic(c30, h30, l30, 14)
    stoch_m15 = calc_stochastic(c15, h15, l15, 14)
    stoch_m1 = calc_stochastic(c1, h1, l1, 14)
    cci_m15 = calc_cci(c15, h15, l15, 20)
    atr_m15 = calc_atr(c15, h15, l15, 14)

    # 1. Update lifecycle of existing Active / Running signals & record exact closed_at timestamps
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

        raw_created = sig.get("created_at") or (
            sig["timeline"][0]["time"] if sig.get("timeline") else fmt_wat(now_wat)
        )
        created_dt = parse_wat(raw_created, now_wat)
        age_mins = (now_wat - created_dt).total_seconds() / 60.0
        matched = bool(sig.get("entry_matched", False)) or (status == "Running")

        # Pending Order Matching & 27-Minute Expiration
        if not matched:
            touched = (window_low <= entry <= window_high) or abs(current_price - entry) <= 0.35
            if touched:
                now_str = fmt_wat(now_wat)
                sig["entry_matched"] = True
                sig["matched_at"] = now_str
                sig["status"] = "Running"
                sig["timeline"].append(
                    {"event": "Entry Matched", "time": now_str, "pips": ""}
                )
                matched = True
            elif age_mins >= 27.0:
                now_str = fmt_wat(now_wat)
                sig["status"] = "Cancelled"
                sig["closed_at"] = now_str
                sig["total_pips"] = "+0.0"
                sig["timeline"].append(
                    {"event": "Cancelled", "time": now_str, "pips": ""}
                )
                continue

        # Active Trade Management: Instant TP1/TP2/TP3 flags + exact closed_at timestamp
        if matched:
            matched_dt = parse_wat(sig.get("matched_at", raw_created), now_wat)
            held_mins = (now_wat - matched_dt).total_seconds() / 60.0
            now_str = fmt_wat(now_wat)

            if is_buy:
                if not sig.get("tp1_hit") and window_high >= tp1:
                    sig["tp1_hit"] = True
                    sig["total_pips"] = "+30.0"
                    sig["timeline"].append(
                        {"event": "TP1 Hit", "time": now_str, "pips": ""}
                    )
                if sig.get("tp1_hit") and not sig.get("tp2_hit") and window_high >= tp2:
                    sig["tp2_hit"] = True
                    sig["total_pips"] = "+50.0"
                    sig["timeline"].append(
                        {"event": "TP2 Hit", "time": now_str, "pips": ""}
                    )
                if sig.get("tp2_hit") and not sig.get("tp3_hit") and window_high >= tp3:
                    sig["tp3_hit"] = True
                    final_pips = round((tp3 - entry) * 10, 1)
                    sig["status"] = "Completed"
                    sig["closed_at"] = now_str
                    sig["total_pips"] = f"+{final_pips:.1f}"
                    sig["timeline"].append(
                        {
                            "event": "TP3 Hit",
                            "time": now_str,
                            "pips": f"+{int(round(final_pips))} Pips",
                        }
                    )
                    continue

                if window_low <= sl:
                    loss_pips = round((sl - entry) * 10, 1)
                    sig["status"] = "SL Hit"
                    sig["closed_at"] = now_str
                    sig["total_pips"] = f"{loss_pips:.1f}"
                    sig["timeline"].append(
                        {
                            "event": "SL Hit",
                            "time": now_str,
                            "pips": f"{int(round(loss_pips))} Pips",
                        }
                    )
                    continue

                if held_mins >= 90.0:
                    exit_pips = round((current_price - entry) * 10, 1)
                    sign_str = "+" if exit_pips >= 0 else ""
                    sig["status"] = "Exited"
                    sig["closed_at"] = now_str
                    sig["total_pips"] = f"{sign_str}{exit_pips:.1f}"
                    sig["timeline"].append(
                        {
                            "event": "Exit",
                            "time": now_str,
                            "pips": f"{sign_str}{int(round(exit_pips))} Pips",
                        }
                    )
                    continue
            else:
                if not sig.get("tp1_hit") and window_low <= tp1:
                    sig["tp1_hit"] = True
                    sig["total_pips"] = "+30.0"
                    sig["timeline"].append(
                        {"event": "TP1 Hit", "time": now_str, "pips": ""}
                    )
                if sig.get("tp1_hit") and not sig.get("tp2_hit") and window_low <= tp2:
                    sig["tp2_hit"] = True
                    sig["total_pips"] = "+50.0"
                    sig["timeline"].append(
                        {"event": "TP2 Hit", "time": now_str, "pips": ""}
                    )
                if sig.get("tp2_hit") and not sig.get("tp3_hit") and window_low <= tp3:
                    sig["tp3_hit"] = True
                    final_pips = round((entry - tp3) * 10, 1)
                    sig["status"] = "Completed"
                    sig["closed_at"] = now_str
                    sig["total_pips"] = f"+{final_pips:.1f}"
                    sig["timeline"].append(
                        {
                            "event": "TP3 Hit",
                            "time": now_str,
                            "pips": f"+{int(round(final_pips))} Pips",
                        }
                    )
                    continue

                if window_high >= sl:
                    loss_pips = round((entry - sl) * 10, 1)
                    sig["status"] = "SL Hit"
                    sig["closed_at"] = now_str
                    sig["total_pips"] = f"{loss_pips:.1f}"
                    sig["timeline"].append(
                        {
                            "event": "SL Hit",
                            "time": now_str,
                            "pips": f"{int(round(loss_pips))} Pips",
                        }
                    )
                    continue

                if held_mins >= 90.0:
                    exit_pips = round((entry - current_price) * 10, 1)
                    sign_str = "+" if exit_pips >= 0 else ""
                    sig["status"] = "Exited"
                    sig["closed_at"] = now_str
                    sig["total_pips"] = f"{sign_str}{exit_pips:.1f}"
                    sig["timeline"].append(
                        {
                            "event": "Exit",
                            "time": now_str,
                            "pips": f"{sign_str}{int(round(exit_pips))} Pips",
                        }
                    )
                    continue

    # Backfill closed_at from last timeline event if any historical item lacks it
    for sig in signals:
        if sig.get("status") in HISTORY_STATUSES and not sig.get("closed_at"):
            tl = sig.get("timeline", [])
            if tl:
                sig["closed_at"] = tl[-1].get("time", sig.get("created_at", ""))

    # 2. Multi-Timeframe Cascade Confluence Gate (M30 -> M15 -> M5 -> M1)
    active_signals = [s for s in signals if s.get("status") in ("Active", "Running")]
    active_count = len(active_signals)

    recently_created = False
    for s in active_signals:
        cdt = parse_wat(s.get("created_at", ""), now_wat)
        if (now_wat - cdt).total_seconds() / 60.0 < 10.0:
            recently_created = True
            break

    if abs(current_price - ema100_m30) >= 4.0:
        struct_tf = "M30"
        ema_ref = ema100_m30
    else:
        struct_tf = "M15"
        ema_ref = ema100_m15

    ema_diff = round(abs(current_price - ema_ref), 2)
    is_bullish_structure = current_price > ema_ref
    is_bearish_structure = current_price < ema_ref

    mom_tf = None
    rsi_val = 50
    valid_buy = False
    valid_sell = False

    cascade = [
        ("M30", macd_m30_pos, rsi_m30),
        ("M15", macd_m15_pos, rsi_m15),
        ("M5", macd_m5_pos, rsi_m5),
        ("M1", macd_m1_pos, rsi_m1),
    ]

    if is_bullish_structure:
        for tf_name, m_pos, r_val in cascade:
            if m_pos and r_val >= 52:
                valid_buy = True
                mom_tf = tf_name
                rsi_val = r_val
                break
    elif is_bearish_structure:
        for tf_name, m_pos, r_val in cascade:
            if (not m_pos) and r_val <= 47:
                valid_sell = True
                mom_tf = tf_name
                rsi_val = r_val
                break

    next_ticket_num = 18500
    for s in signals:
        t = str(s.get("ticket", "")).replace("#", "")
        if t.isdigit() and int(t) >= next_ticket_num:
            next_ticket_num = int(t) + 1

    if active_count < 3 and not recently_created and (valid_buy or valid_sell):
        session_str = get_session_label(now_wat.hour)
        swing_high = round(max(h30[-24:]), 2)
        swing_low = round(min(l30[-24:]), 2)

        if valid_buy:
            trend_text = f"{struct_tf} price above EMA100 by {ema_diff:.2f}, BUY structure intact."
            macd_text = f"MACD({mom_tf}) positive"
            rsi_text = f"RSI({mom_tf})={rsi_val}"
            sup_dist = round(abs(current_price - swing_low))
            target_px = round(current_price + 20.0)
            plan_text = f"Support {round(swing_low)} ({sup_dist}pts away), target toward {target_px}."
            order_plans = [
                ("BUY LIMIT", round(current_price - 0.35, 2), 9.00, 4.00),
                ("BUY STOP", round(current_price + 1.10, 2), 9.00, 4.00),
            ]
        else:
            trend_text = f"{struct_tf} price below EMA100 by {ema_diff:.2f}, SELL structure intact."
            macd_text = f"MACD({mom_tf}) negative"
            rsi_text = f"RSI({mom_tf})={rsi_val}"
            res_dist = round(abs(swing_high - current_price))
            target_px = round(current_price - 20.0)
            plan_text = f"Resistance {round(swing_high)} ({res_dist}pts away), target toward {target_px}."
            order_plans = [
                ("SELL LIMIT", round(current_price + 0.35, 2), 9.00, 4.00),
                ("SELL STOP", round(current_price - 1.20, 2), 9.00, 4.00),
            ]

        risk_notes = []
        if mom_tf == "M1" and (stoch_m1 < 20 or stoch_m1 > 80):
            risk_notes.append(
                "Stoch oversold on M1" if stoch_m1 < 20 else "Stoch overbought on M1"
            )
        elif stoch_m30 < 20 or stoch_m15 < 20:
            risk_notes.append("Stoch oversold on M30")
        elif stoch_m30 > 80 or stoch_m15 > 80:
            risk_notes.append("Stoch overbought on M15")
        else:
            risk_notes.append(f"Stoch={stoch_m30} neutral on M30")
        if abs(cci_m15) > 100:
            risk_notes.append("CCI extreme on M15")
        risk_text = f"{', '.join(risk_notes)}, manage position size."

        for idx, (otype, entry_p, tp3_pts, sl_pts) in enumerate(order_plans):
            if active_count >= 3:
                break
            if "BUY" in otype:
                tp1_p = round(entry_p + 3.00, 2)
                tp2_p = round(entry_p + 5.00, 2)
                tp3_p = round(entry_p + tp3_pts, 2)
                sl_p = round(entry_p - sl_pts, 2)
            else:
                tp1_p = round(entry_p - 3.00, 2)
                tp2_p = round(entry_p - 5.00, 2)
                tp3_p = round(entry_p - tp3_pts, 2)
                sl_p = round(entry_p + sl_pts, 2)

            created_str = fmt_wat(now_wat)
            new_sig = {
                "ticket": f"#{next_ticket_num + idx}",
                "symbol": "XAUUSD",
                "order_type": otype,
                "status": "Active",
                "entry_matched": False,
                "grade": "A",
                "total_pips": "+0.0",
                "entry": f"{entry_p:.2f}",
                "tp1": f"{tp1_p:.2f}",
                "tp1_hit": False,
                "tp2": f"{tp2_p:.2f}",
                "tp2_hit": False,
                "tp3": f"{tp3_p:.2f}",
                "tp3_hit": False,
                "sl": f"{sl_p:.2f}",
                "timeframe": mom_tf,
                "created_at": created_str,
                "closed_at": "",
                "timeline": [
                    {"event": "Signal Created", "time": created_str, "pips": ""},
                ],
                "ai_summary": trend_text,
                "structure_trend": trend_text,
                "macd": macd_text,
                "rsi": rsi_text,
                "volatility": f"ATR={atr_m15:.2f} (low), {session_str}.",
                "price_plan": plan_text,
                "risk": risk_text,
            }
            signals.insert(0, new_sig)
            active_count += 1

    signals = signals[:150]

    # 3. Recalculate Overview Metrics (TP3 / SL Hit / Exited only; excludes Closed/BE)
    history_all = [s for s in signals if s.get("status") in HISTORY_STATUSES]
    tracked_all = [
        s for s in history_all
        if s.get("status") in ("Completed", "SL Hit", "Exited")
    ]
    wins_all = [
        s for s in tracked_all
        if s.get("status") == "Completed"
        or (
            s.get("status") == "Exited"
            and float(str(s.get("total_pips", "0")).replace("+", "")) > 0
        )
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
    db["live_price"] = current_price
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
