#!/usr/bin/env python3
"""Summarise Lane Tower Wars perf-log CSVs (client per-frame / server per-tick).

Usage:
  python3 tools/perf_log_summary.py FILE [FILE ...] [--top N] [--column NAME]
                                         [--context N] [--around-summon 2.0]

Examples:
  python3 tools/perf_log_summary.py ~/.local/share/godot/app_userdata/"Lane Tower Wars"/perf_logs/client_online_*.csv
  python3 tools/perf_log_summary.py --around-summon 2.0 client_online_*.csv
  python3 tools/perf_log_summary.py server_*.csv --column snap_ms --top 15
"""
import argparse
import glob
import os
import sys

CLIENT_DEFAULT_COLS = ["dt_ms", "proc_ms"]
SERVER_DEFAULT_COLS = ["wall_ms", "gap_ms", "snap_ms"]
CLIENT_CONTEXT = ["frame", "dt_ms", "proc_ms", "draw_ms", "sim_ms", "poll_ms", "apply_ms",
                  "ev_ms", "snap_n", "snap_bytes", "ev_n", "monsters", "lane_monsters",
                  "snap_age_ms", "rtt_ms", "summon_req", "overlay"]
SERVER_CONTEXT = ["tick", "t", "gap_ms", "wall_ms", "ai_ms", "step_ms", "snap_ms",
                  "snap_n", "snap_bytes", "snap_bytes_max", "snap_reliable", "ev_n",
                  "viewers", "monsters", "accum_ms"]


def parse_file(path):
    meta = {}
    summary = []
    header = None
    rows = []
    tail_meta = {}
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.rstrip("\r\n")
            if not line:
                continue
            if line.startswith("#"):
                body = line[1:].strip()
                if body.startswith("summary "):
                    summary.append(body)
                elif "=" in body:
                    k, v = body.split("=", 1)
                    k = k.strip()
                    if header is None:
                        meta[k] = v
                    else:
                        tail_meta[k] = v
                continue
            if header is None:
                header = line.split(",")
                continue
            parts = line.split(",")
            row = {}
            for i, name in enumerate(header):
                val = parts[i] if i < len(parts) else ""
                try:
                    row[name] = float(val)
                except ValueError:
                    row[name] = val
            rows.append(row)
    return meta, header or [], rows, summary, tail_meta


def num(row, col):
    v = row.get(col)
    return v if isinstance(v, (int, float)) else None


def fmt_row(row, cols):
    out = []
    for c in cols:
        v = row.get(c)
        if v is None:
            continue
        if isinstance(v, float):
            out.append(f"{c}={v:.2f}" if abs(v) < 100000 else f"{c}={v:.0f}")
        else:
            out.append(f"{c}={v}")
    return " ".join(out)


def show_file(path, args):
    meta, header, rows, summary, tail = parse_file(path)
    print("=" * 78)
    print(path)
    print(f"rows={len(rows)} columns={len(header)}")
    if meta:
        keys = ["role", "mode", "version", "seed", "time_limit", "snapshot_hz", "seats", "started_at"]
        print("meta: " + " ".join(f"{k}={meta[k]}" for k in keys if k in meta))
        for k, v in meta.items():
            if k not in keys:
                print(f"  meta {k}={v}")
    for s in summary:
        print("  # " + s)
    if tail:
        print("tail: " + " ".join(f"{k}={v}" for k, v in tail.items()))
    if not rows:
        return

    is_server = "tick" in header and "dt_ms" not in header
    ctx_cols = ([c for c in SERVER_CONTEXT if c in header] if is_server
                else [c for c in CLIENT_CONTEXT if c in header])
    metric_cols = args.column or (SERVER_DEFAULT_COLS if is_server else CLIENT_DEFAULT_COLS)
    metric_cols = [c for c in metric_cols if c in header]

    for col in metric_cols:
        vals = sorted(v for r in rows if (v := num(r, col)) is not None)
        if not vals:
            continue
        n = len(vals)
        def pct(p):
            t = max(0.0, min(1.0, p)) * (n - 1)
            lo = int(t)
            hi = min(lo + 1, n - 1)
            return vals[lo] + (vals[hi] - vals[lo]) * (t - lo)
        avg = sum(vals) / n
        print(f"  stats {col:<11} n={n} avg={avg:.2f} p50={pct(.5):.2f} "
              f"p95={pct(.95):.2f} p99={pct(.99):.2f} max={vals[-1]:.2f}")

    if args.top > 0 and metric_cols:
        for col in metric_cols:
            indexed = [(num(r, col), i) for i, r in enumerate(rows) if num(r, col) is not None]
            if not indexed:
                continue
            indexed.sort(reverse=True)
            print(f"  -- top {args.top} by {col} --")
            for val, i in indexed[:args.top]:
                lo = max(0, i - args.context)
                hi = min(len(rows), i + args.context + 1)
                for j in range(lo, hi):
                    mark = ">>" if j == i else "  "
                    print(f"  {mark} [{j:>5}] {fmt_row(rows[j], ctx_cols)}")
                if hi - lo > 1:
                    print("  " + "-" * 60)

    if args.around_summon > 0 and "summon_req" in header:
        summons = [i for i, r in enumerate(rows) if num(r, "summon_req") == 1]
        print(f"  -- around summon ({args.around_summon:.1f}s windows, {len(summons)} summons) --")
        if not summons:
            print("  (no summon_req=1 rows)")
        for idx, i in enumerate(summons[: args.max_summons]):
            t0 = num(rows[i], "sim_t")
            win = []
            for j in range(i, len(rows)):
                tj = num(rows[j], "sim_t")
                if t0 is None or tj is None or tj - t0 <= args.around_summon:
                    win.append(rows[j])
                else:
                    break
            if not win:
                continue
            dts = [num(r, "dt_ms") for r in win if num(r, "dt_ms") is not None]
            procs = [num(r, "proc_ms") for r in win if num(r, "proc_ms") is not None]
            def sm(vals):
                return f"max={max(vals):.2f} avg={sum(vals)/len(vals):.2f}" if vals else "n/a"
            print(f"  summon#{idx+1} row={i} frame={rows[i].get('frame')} sim_t={t0} "
                  f"frames={len(win)} dt_ms[{sm(dts)}] proc_ms[{sm(procs)}]")
            for r in win[: args.window_rows]:
                print("       " + fmt_row(r, ctx_cols))
            if len(win) > args.window_rows:
                print(f"       ... ({len(win) - args.window_rows} more frames)")
        if len(summons) > args.max_summons:
            print(f"  ... ({len(summons) - args.max_summons} more summons omitted; use --max-summons)")


def main(argv):
    ap = argparse.ArgumentParser(description="Summarise Lane Tower Wars perf-log CSVs")
    ap.add_argument("files", nargs="+", help="CSV path(s) or glob(s)")
    ap.add_argument("--top", type=int, default=5, help="show N slowest rows per metric (0 = off)")
    ap.add_argument("--context", type=int, default=1, help="rows before/after each top row")
    ap.add_argument("--column", action="append", help="metric column(s) to rank by (repeatable)")
    ap.add_argument("--around-summon", type=float, default=0.0,
                    help="client only: show a window of SEC seconds after each summon_req=1")
    ap.add_argument("--max-summons", type=int, default=20)
    ap.add_argument("--window-rows", type=int, default=12)
    args = ap.parse_args(argv)

    paths = []
    for pat in args.files:
        expanded = glob.glob(os.path.expanduser(pat))
        paths.extend(expanded if expanded else [os.path.expanduser(pat)])
    paths = [p for p in paths if os.path.isfile(p)]
    if not paths:
        print("no files matched", file=sys.stderr)
        return 1
    for p in paths:
        try:
            show_file(p, args)
        except OSError as exc:
            print(f"{p}: {exc}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
