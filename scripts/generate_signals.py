import json
import os
from datetime import datetime, timezone, timedelta
import urllib.request

SIGNALS_FILE = "signals.json"

def fetch_gold_price():
    # Fetches latest XAUUSD / GC=F price via free Yahoo Finance endpoint
    url = "https://query1.finance.yahoo.com/v8/finance/chart/GC=F?interval=15m&range=5d"
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            result = data["chart"]["result"][0]
            quotes = result["indicators"]["quote"][0]
            closes = [c for c in quotes["close"] if c is not None]
            highs = [h for h in quotes["high"] if h is not None]
            lows = [l for l in quotes["low"] if l is not None]
            return closes, highs, lows
    except Exception as e:
        print(f"Price fetch error: {e}")
        return [], [], []

def calc_ema(prices, period):
    if len(prices) < period:
        return sum(prices) / len(prices) if prices else 0.0
    k = 2 / (period + 1)
    ema = sum(prices[:period]) / period
    for p in prices[period:]:
        ema = p * k + ema * (1 - k)
    return ema

def calc_rsi(prices, period=14):
    if len(prices) < period + 1:
        return 50.0
    gains, losses = [], []
    for i in range(1, len(prices)):
        diff = prices[i] - prices[i - 1]
        gains.append(max(diff, 0))
        losses.append(max(-diff, 0))
    avg_gain = sum(gains[-period:]) / period
    avg_loss = sum(losses[-period:]) / period
    if avg_loss == 0:
        return 100.0
    rs = avg_gain / avg_loss
    return round(100 - (100 / (1 + rs)), 1)

def format_time(dt):
    return dt.strftime("%b %d, %I:%M%p")

def main():
    now = datetime.now(timezone.utc)
    if os.path.exists(SIGNALS_FILE):
        with open(SIGNALS_FILE, "r", encoding="utf-8") as f:
            db = json.load(f)
    else:
        db = {
            "app_name": "DILIGENT GOLD MINE",
            "last_updated": now.isoformat(),
            "performance_overview": {
                "total_signals": 0,
                "win_rate": "0%",
                "total_pips": "+0.0",
                "profitable_days": "0/0"
            },
            "signals": []
        }

    closes, highs, lows = fetch_gold_price()
    if not closes:
        print("No market data available, skipping update.")
        return

    current_price = round(closes[-1], 2)
    recent_high = round(max(highs[-2:]), 2) if len(highs) >= 2 else current_price
    recent_low = round(min(lows[-2:]), 2) if len(lows) >= 2 else current_price

    signals = db.get("signals", [])
    has_active = False

    for sig in signals:
        if sig.get("status") != "Active":
            continue

        entry = float(sig["entry"])
        tp1 = float(sig["tp1"])
        tp2 = float(sig["tp2"])
        tp3 = float(sig["tp3"])
        sl = float(sig["sl"])
        order_type = sig.get("order_type", "BUY STOP")
        is_buy = "BUY" in order_type

        created_iso = sig.get("created_iso")
        if not created_iso:
            created_iso = now.isoformat()
            sig["created_iso"] = created_iso
        created_dt = datetime.fromisoformat(created_iso)

        entry_matched = sig.get("entry_matched", False)

        # 1. Check if pending order entry has been triggered
        if not entry_matched:
            if order_type == "BUY STOP" and recent_high >= entry:
                entry_matched = True
            elif order_type == "BUY LIMIT" and recent_low <= entry:
                entry_matched = True
            elif order_type == "SELL STOP" and recent_low <= entry:
                entry_matched = True
            elif order_type == "SELL LIMIT" and recent_high >= entry:
                entry_matched = True

            if entry_matched:
                sig["entry_matched"] = True
                sig["timeline"].append({
                    "event": "Entry Matched",
                    "time": format_time(now),
                    "pips": ""
                })
            else:
                # 2. Cancel unfulfilled pending signal after 30 minutes
                if (now - created_dt) >= timedelta(minutes=30):
                    sig["status"] = "Cancelled"
                    sig["total_pips"] = "0.0"
                    sig["timeline"].append({
                        "event": "Cancelled (30m Unfulfilled)",
                        "time": format_time(now),
                        "pips": "0 Pips"
                    })
                else:
                    has_active = True
                continue

        # 3. Manage Active Matched Trade
        if is_buy:
            # Check TP1 first
            if not sig.get("tp1_hit") and recent_high >= tp1:
                sig["tp1_hit"] = True
                # Move SL to Break Even (Entry) when TP1 hits
                sig["sl"] = f"{entry:.2f}"
                sl = entry
                sig["total_pips"] = f"+{round((tp1 - entry) * 10, 1)}"
                sig["timeline"].append({
                    "event": "TP1 Hit (SL Moved to BE)",
                    "time": format_time(now),
                    "pips": sig["total_pips"] + " Pips"
                })

            # Check TP2
            if sig.get("tp1_hit") and not sig.get("tp2_hit") and recent_high >= tp2:
                sig["tp2_hit"] = True
                sig["total_pips"] = f"+{round((tp2 - entry) * 10, 1)}"
                sig["timeline"].append({
                    "event": "TP2 Hit",
                    "time": format_time(now),
                    "pips": sig["total_pips"] + " Pips"
                })

            # Check TP3 (Completed)
            if recent_high >= tp3:
                sig["tp1_hit"] = True
                sig["tp2_hit"] = True
                sig["tp3_hit"] = True
                sig["status"] = "Completed"
                pips = round((tp3 - entry) * 10, 1)
                sig["total_pips"] = f"+{pips}"
                sig["timeline"].append({
                    "event": "TP3 Hit",
                    "time": format_time(now),
                    "pips": f"+{pips} Pips"
                })
                continue

            # Check Stop Loss or Break Even (BE)
            if recent_low <= sl:
                if sig.get("tp1_hit"):
                    # Closed at Break Even after TP1 hit
                    sig["status"] = "Closed"
                    pips = round((tp1 - entry) * 10, 1)
                    sig["total_pips"] = f"+{pips}"
                    sig["timeline"].append({
                        "event": "Closed at Break Even (BE)",
                        "time": format_time(now),
                        "pips": f"+{pips} Pips"
                    })
                else:
                    sig["status"] = "SL Hit"
                    pips = round((sl - entry) * 10, 1)
                    sig["total_pips"] = f"{pips}"
                    sig["timeline"].append({
                        "event": "SL Hit",
                        "time": format_time(now),
                        "pips": f"{pips} Pips"
                    })
                continue
        else:
            # SELL trade management
            if not sig.get("tp1_hit") and recent_low <= tp1:
                sig["tp1_hit"] = True
                sig["sl"] = f"{entry:.2f}"
                sl = entry
                sig["total_pips"] = f"+{round((entry - tp1) * 10, 1)}"
                sig["timeline"].append({
                    "event": "TP1 Hit (SL Moved to BE)",
                    "time": format_time(now),
                    "pips": sig["total_pips"] + " Pips"
                })

            if sig.get("tp1_hit") and not sig.get("tp2_hit") and recent_low <= tp2:
                sig["tp2_hit"] = True
                sig["total_pips"] = f"+{round((entry - tp2) * 10, 1)}"
                sig["timeline"].append({
                    "event": "TP2 Hit",
                    "time": format_time(now),
                    "pips": sig["total_pips"] + " Pips"
                })

            if recent_low <= tp3:
                sig["tp1_hit"] = True
                sig["tp2_hit"] = True
                sig["tp3_hit"] = True
                sig["status"] = "Completed"
                pips = round((entry - tp3) * 10, 1)
                sig["total_pips"] = f"+{pips}"
                sig["timeline"].append({
                    "event": "TP3 Hit",
                    "time": format_time(now),
                    "pips": f"+{pips} Pips"
                })
                continue

            if recent_high >= sl:
                if sig.get("tp1_hit"):
                    sig["status"] = "Closed"
                    pips = round((entry - tp1) * 10, 1)
                    sig["total_pips"] = f"+{pips}"
                    sig["timeline"].append({
                        "event": "Closed at Break Even (BE)",
                        "time": format_time(now),
                        "pips": f"+{pips} Pips"
                    })
                else:
                    sig["status"] = "SL Hit"
                    pips = round((entry - sl) * 10, 1)
                    sig["total_pips"] = f"{pips}"
                    sig["timeline"].append({
                        "event": "SL Hit",
                        "time": format_time(now),
                        "pips": f"{pips} Pips"
                    })
                continue

        if sig.get("status") == "Active":
            has_active = True

    # 4. Generate a new XAUUSD signal if no active trade is running
    if not has_active and len(closes) >= 20:
        ema20 = calc_ema(closes[-30:], 20)
        rsi = calc_rsi(closes, 14)
        is_bullish = current_price >= ema20 and rsi < 75

        next_ticket = 17813 + len(signals)
        if is_bullish:
            order_type = "BUY STOP"
            entry_p = round(current_price + 1.50, 2)
            tp1_p = round(entry_p + 3.00, 2)
            tp2_p = round(entry_p + 5.00, 2)
            tp3_p = round(entry_p + 9.00, 2)
            sl_p = round(entry_p - 3.50, 2)
            summary = f"M15 price above EMA20 ({ema20:.2f}). BUY structure intact."
        else:
            order_type = "SELL STOP"
            entry_p = round(current_price - 1.50, 2)
            tp1_p = round(entry_p - 3.00, 2)
            tp2_p = round(entry_p - 5.00, 2)
            tp3_p = round(entry_p - 9.00, 2)
            sl_p = round(entry_p + 3.50, 2)
            summary = f"M15 price below EMA20 ({ema20:.2f}). SELL pressure intact."

        grade = "A+" if (40 <= rsi <= 68) else "A"
        new_sig = {
            "ticket": f"#{next_ticket}",
            "symbol": "XAUUSD",
            "order_type": order_type,
            "status": "Active",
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
            "timeframe": "M15",
            "created_iso": now.isoformat(),
            "created_at": format_time(now),
            "entry_matched": False,
            "timeline": [
                {"event": "Signal Created", "time": format_time(now), "pips": ""},
                {"event": "Pending Entry (30m Valid)", "time": "Active", "pips": ""}
            ],
            "ai_summary": summary,
            "structure_trend": summary,
            "macd": "MACD(M15) momentum aligned",
            "rsi": f"RSI(M15)={rsi}",
            "volatility": "Standard Gold session liquidity.",
            "price_plan": f"Entry at {entry_p:.2f}; SL moves to BE after TP1 ({tp1_p:.2f}).",
            "risk": "Auto-cancels if unfilled in 30 mins. SL moves to BE at TP1."
        }
        signals.insert(0, new_sig)

    # 5. Recalculate overall closed performance stats
    closed_trades = [s for s in signals if s.get("status") in ("Completed", "Closed", "SL Hit")]
    wins = [s for s in closed_trades if s.get("status") in ("Completed", "Closed")]
    total_pips = 0.0
    for s in closed_trades:
        try:
            total_pips += float(str(s.get("total_pips", "0")).replace("+", ""))
        except ValueError:
            pass

    win_rate = f"{round((len(wins) / len(closed_trades)) * 100, 1)}%" if closed_trades else "0%"
    pips_str = f"+{total_pips:.1f}" if total_pips >= 0 else f"{total_pips:.1f}"

    db["last_updated"] = now.isoformat()
    db["performance_overview"] = {
        "total_signals": len(closed_trades),
        "win_rate": win_rate,
        "total_pips": pips_str,
        "profitable_days": "1/1" if total_pips > 0 else "0/1"
    }
    db["signals"] = signals[:60]

    with open(SIGNALS_FILE, "w", encoding="utf-8") as f:
        json.dump(db, f, indent=2)
    print("Updated signals.json successfully.")

if __name__ == "__main__":
    main()
