#!/usr/bin/env python3
"""Build the AgentPay demo video (1280x720, 30fps).

Content is VERBATIM from the real live runs on Aevum testnet (chain 44005),
2 Dec 2026: `node agent/deploy.mjs` and `node agent/demo.mjs`.
Only the pacing is animated; no output text is invented. Long lines are
rendered in full where they fit; the note() lines' explorer URLs are omitted
on the terminal frames and shown in full on the proof card instead.
"""
import os, subprocess
from PIL import Image, ImageDraw, ImageFont

W, H = 1280, 720
OUT_DIR = "/tmp/aevum-video-frames"
MP4 = "/home/hatch/workspace/hackathons/aevum/agentpay-demo-video.mp4"

BG      = (13, 17, 23)
PANEL   = (22, 27, 34)
TEXT    = (230, 237, 243)
MUTED   = (139, 148, 158)
GREEN   = (63, 185, 80)
BLUE    = (88, 166, 255)
ORANGE  = (240, 136, 62)
BORDER  = (48, 54, 61)

MONO      = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
SANS      = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
SANS_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

def font(path, size):
    return ImageFont.truetype(path, size)

def base():
    img = Image.new("RGB", (W, H), BG)
    return img, ImageDraw.Draw(img)

def wrap(draw, text, fnt, max_w):
    words, lines, cur = text.split(), [], ""
    for w in words:
        t = (cur + " " + w).strip()
        if draw.textlength(t, font=fnt) <= max_w:
            cur = t
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines

# ---------------- cards ----------------

def card_title():
    img, d = base()
    d.rectangle([0, 0, W, 6], fill=BLUE)
    d.text((64, 56), "AEVUM BUILDER CHALLENGE #1  ·  DORAHACKS  ·  2 DEC 2026", font=font(SANS_BOLD, 22), fill=MUTED)
    d.text((64, 110), "AgentPay", font=font(SANS_BOLD, 72), fill=TEXT)
    d.text((64, 196), "Scoped invoice payments for AI agents", font=font(SANS_BOLD, 36), fill=ORANGE)
    d.rounded_rectangle([64, 300, W - 64, 520], radius=16, fill=PANEL, outline=BORDER, width=2)
    claim = ("An agent pays an invoice only inside a spending cap the user set, "
             "only for the exact amount a merchant signed, and only once — "
             "every payment leaves a verifiable receipt on-chain.")
    y = 330
    for line in wrap(d, claim, font(SANS, 30), W - 64 * 2 - 60):
        d.text((96, y), line, font=font(SANS, 30), fill=TEXT)
        y += 46
    d.text((64, 580), "Live on Aevum testnet (chain 44005)  ·  Deployed + demoed 2 Dec 2026",
           font=font(SANS_BOLD, 24), fill=GREEN)
    return img

def card_proof():
    img, d = base()
    d.rectangle([0, 0, W, 6], fill=GREEN)
    d.text((64, 40), "EVERY TRANSACTION IS ON-CHAIN — EXPLORER-TEST.QDAY.INFO", font=font(SANS_BOLD, 22), fill=GREEN)
    rows = [
        ("AgentPay contract", "0x49c1205aecde88d2cd0122e67c7681711776bc6b"),
        ("Deploy tx",         "0x9ec014ce119f245527554f20dd1c1beb4a69463fa473757969ed9427e5b79061"),
        ("Session #2 created","0xa3be702620907a039c79c41ea6004d57424f503a352eeeb265692b8246006a79"),
        ("Approve 10 tUSD8",  "0x1621245b90a62dafd8319c9bb77be99ab85ff9316fae7a82157057f94b0ca753"),
        ("Invoice #1 paid",   "0xe7d6a7f7ab8d10c4ffc8519382c1e501e534180f25d89c7950574a5d9a4e166d"),
        ("Invoice #2 paid",   "0xc15b940d4f5fa6e5fe3a7552896aee639dcd723acae29638c90555cba5058368"),
        ("Session revoked",   "0x3b13ee11ee8d8b1cb33a5cdd3c75902a771722e40ea49fb3b2a74cb3a3eb418b"),
    ]
    f_label = font(SANS_BOLD, 20)
    f_hash = font(MONO, 17)
    y = 92
    for label, h in rows:
        d.text((64, y), label, font=f_label, fill=TEXT)
        d.text((64, y + 26), h, font=f_hash, fill=MUTED)
        y += 62
    d.text((64, H - 48), "Full hashes + demo-results.json in the public repo  ·  Track: Invoice Payments",
           font=font(SANS, 20), fill=MUTED)
    return img

def card_close():
    img, d = base()
    d.rectangle([0, 0, W, 6], fill=ORANGE)
    d.text((64, 56), "WHAT THE LIVE DEMO PROVED", font=font(SANS_BOLD, 26), fill=ORANGE)
    bullets = [
        "Session #2: spent 3.50 / 10.00 tUSD8, then revoked by the payer.",
        "Merchant received exactly 3.50 tUSD8 — verified on-chain.",
        "Double-pay, over-cap, tampered amount and pay-after-revoke all reverted.",
        "The agent never held funds or the user's key.",
    ]
    y = 140
    for text in bullets:
        d.text((64, y), "•", font=font(SANS_BOLD, 30), fill=GREEN)
        for line in wrap(d, text, font(SANS, 30), W - 64 * 2 - 40):
            d.text((104, y), line, font=font(SANS, 30), fill=TEXT)
            y += 46
        y += 14
    d.rounded_rectangle([64, 520, W - 64, 640], radius=16, fill=PANEL, outline=BORDER, width=2)
    d.text((96, 552), "AgentPay  ·  Aevum Builder Challenge #1  ·  Solo: AbiTatang",
           font=font(SANS_BOLD, 28), fill=TEXT)
    d.text((64, 672), "Repo: github.com/Omooii/AgentPay  ·  Testnet only, no real funds",
           font=font(SANS, 20), fill=MUTED)
    return img

# ---------------- terminal ----------------

DEPLOY_CMD = "node agent/deploy.mjs"
DEPLOY_LINES = [
    "RPC        : https://rpc-test.qday.info",
    "Chain      : 44005 (Aevum Testnet)",
    "Payer      : 0x0f9C24dF885e525586dC3290255847F16a467adA",
    "tUSD8      : 0x456569838f1d43009A91ebA4263147Afd7233483",
    "Block      : 4646859",
    "tQDAY bal  : 1000000000000000000 wei (1 tQDAY)",
    "tUSD8 bal  : 5000000 (5 tUSD8)",
    "Deploy tx  : 0x9ec014ce119f245527554f20dd1c1beb4a69463fa473757969ed9427e5b79061",
    "AgentPay   : 0x49c1205aecde88d2cd0122e67c7681711776bc6b",
    "Block      : 4646863  gas used: 1095929",
    "Config written to agentpay.config.json",
]

DEMO_CMD = "node agent/demo.mjs"
DEMO_LINES_1 = [
    "Chain 44005 @ https://rpc-test.qday.info — block 4646934",
    "AgentPay : 0x49c1205aecde88d2cd0122e67c7681711776bc6b",
    "Payer    : 0x0f9C24dF885e525586dC3290255847F16a467adA",
    "Token    : 0x456569838f1d43009A91ebA4263147Afd7233483",
    "Agent    : 0x77016F5e77F3C3d2333A8959bE3298Be9E60d591",
    "Merchant : 0xd01553A71F8EC73A8c22745b9D2dC16072f3aA39",
    "Payer tUSD8 balance: 5.00 tUSD8",
    "Agent funded with 0.05 gas token",
    "Session created  0xa3be7026…006a79  session #2 — cap 10.00, max 5.00 each",
    "Payer approved AgentPay  0x1621245b…0ca753  10.00 tUSD8 allowance",
    "",
    "— Invoice #1 (2.50 tUSD8) —",
    "Invoice #1 paid  0xe7d6a7f7…4e166d  2.50 tUSD8",
    "",
    "— Invoice #2 (1.00 tUSD8) —",
    "Invoice #2 paid  0xc15b940d…058368  1.00 tUSD8",
]
DEMO_LINES_2 = [
    "— Negative cases (each must revert) —",
    "✓ Double-pay invoice #1: reverted",
    "✓ Over per-payment cap (6.00 > 5.00): reverted",
    "✓ Tampered amount (2.50 → 2.60): reverted",
    "Session revoked by payer  0x3b13ee11…3eb418b",
    "✓ Pay after revoke: reverted",
    "",
    "— Final state —",
    "Session #2: spent 3.50 tUSD8 / 10.00 tUSD8, revoked: true",
    "Merchant received: 3.50 tUSD8",
    "Demo complete. Results written to demo-results.json",
]

def term_font_size(lines):
    size = 19
    while size > 12:
        f = font(MONO, size)
        probe = ImageDraw.Draw(Image.new("RGB", (10, 10)))
        if max(probe.textlength(l, font=f) for l in lines if l) <= W - 120:
            return f
        size -= 1
    return font(MONO, 12)

def terminal_frame(cmd, lines, typed_chars, n_lines, footer):
    img, d = base()
    d.text((60, 28), "~/workspace/hackathons/aevum/agent  —  live on Aevum testnet",
           font=font(SANS, 22), fill=MUTED)
    d.line([(60, 68), (W - 60, 68)], fill=BORDER, width=2)
    f = term_font_size([cmd] + lines)
    lh = 36
    y = 92
    d.text((60, y), "$ ", font=f, fill=BLUE)
    px = 60 + d.textlength("$ ", font=f)
    d.text((px, y), cmd[:typed_chars], font=f, fill=TEXT)
    if typed_chars < len(cmd):
        cx = px + d.textlength(cmd[:typed_chars], font=f)
        d.rectangle([cx, y + 4, cx + 12, y + 26], fill=TEXT)
    y += lh + 8
    for line in lines[:n_lines]:
        if line.startswith("✓"):
            d.text((60, y), line, font=f, fill=GREEN)
        elif line.startswith("— "):
            d.text((60, y), line, font=f, fill=ORANGE)
        elif "paid" in line or "Session created" in line or "approved" in line or "revoked by payer" in line:
            d.text((60, y), line, font=f, fill=GREEN)
        elif line.startswith("AgentPay") or line.startswith("Deploy tx"):
            d.text((60, y), line, font=f, fill=BLUE)
        else:
            d.text((60, y), line, font=f, fill=MUTED if line == "" else TEXT)
        y += lh
    d.text((60, H - 44), footer, font=font(SANS, 20), fill=MUTED)
    return img

# ---------------- assemble ----------------

def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for f in os.listdir(OUT_DIR):
        os.remove(os.path.join(OUT_DIR, f))
    states = []
    states.append((card_title(), 5.0))
    for i in range(0, len(DEPLOY_CMD) + 1, 4):
        states.append((terminal_frame(DEPLOY_CMD, DEPLOY_LINES, min(i, len(DEPLOY_CMD)), 0,
                                       "Real deploy output — Aevum testnet, 2 Dec 2026"), 0.12))
    states.append((terminal_frame(DEPLOY_CMD, DEPLOY_LINES, len(DEPLOY_CMD), 0,
                                   "Real deploy output — Aevum testnet, 2 Dec 2026"), 0.6))
    for n in range(1, len(DEPLOY_LINES) + 1):
        states.append((terminal_frame(DEPLOY_CMD, DEPLOY_LINES, len(DEPLOY_CMD), n,
                                       "Real deploy output — Aevum testnet, 2 Dec 2026"), 0.9))
    states.append((terminal_frame(DEPLOY_CMD, DEPLOY_LINES, len(DEPLOY_CMD), len(DEPLOY_LINES),
                                   "Real deploy output — Aevum testnet, 2 Dec 2026"), 3.0))
    for i in range(0, len(DEMO_CMD) + 1, 4):
        states.append((terminal_frame(DEMO_CMD, DEMO_LINES_1, min(i, len(DEMO_CMD)), 0,
                                       "Real demo output — live run, 2 Dec 2026"), 0.12))
    states.append((terminal_frame(DEMO_CMD, DEMO_LINES_1, len(DEMO_CMD), 0,
                                   "Real demo output — live run, 2 Dec 2026"), 0.6))
    for n in range(1, len(DEMO_LINES_1) + 1):
        states.append((terminal_frame(DEMO_CMD, DEMO_LINES_1, len(DEMO_CMD), n,
                                       "Real demo output — live run, 2 Dec 2026"), 0.9))
    states.append((terminal_frame(DEMO_CMD, DEMO_LINES_1, len(DEMO_CMD), len(DEMO_LINES_1),
                                   "Real demo output — live run, 2 Dec 2026"), 2.0))
    for n in range(1, len(DEMO_LINES_2) + 1):
        states.append((terminal_frame(DEMO_CMD, DEMO_LINES_2, len(DEMO_CMD), n,
                                       "Real demo output — live run, 2 Dec 2026 (continued)"), 1.0))
    states.append((terminal_frame(DEMO_CMD, DEMO_LINES_2, len(DEMO_CMD), len(DEMO_LINES_2),
                                   "Real demo output — live run, 2 Dec 2026 (continued)"), 3.0))
    states.append((card_proof(), 12.0))
    states.append((card_close(), 8.0))

    concat_lines = []
    for i, (img, dur) in enumerate(states):
        path = os.path.join(OUT_DIR, "f%04d.png" % i)
        img.save(path)
        concat_lines.append("file '%s'" % path)
        concat_lines.append("duration %.3f" % dur)
    concat_lines.append("file '%s'" % os.path.join(OUT_DIR, "f%04d.png" % (len(states) - 1)))
    with open("/tmp/aevum-video-concat.txt", "w") as fh:
        fh.write("\n".join(concat_lines) + "\n")
    cmd = ["ffmpeg", "-y", "-f", "concat", "-safe", "0",
           "-i", "/tmp/aevum-video-concat.txt",
           "-vf", "fps=30,format=yuv420p",
           "-c:v", "libx264", "-preset", "medium", "-crf", "20",
           "-movflags", "+faststart", MP4]
    subprocess.run(cmd, check=True, capture_output=True, text=True)
    total = sum(d for _, d in states)
    print("wrote", MP4, "duration ~%.1fs, %d states" % (total, len(states)))

if __name__ == "__main__":
    main()
