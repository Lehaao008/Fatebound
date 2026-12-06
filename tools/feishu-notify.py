"""把一条消息发到飞书群的自定义机器人（webhook）。

只用标准库。签名按飞书文档：string_to_sign = f"{timestamp}\\n{secret}"，
以它为 HMAC-SHA256 的密钥、空字符串为消息体，结果 Base64。

用法：
    python tools/feishu-notify.py --text "hello"
    python tools/feishu-notify.py --title "push" --text "..." --link https://...
    echo "多行内容" | python tools/feishu-notify.py --stdin
    python tools/feishu-notify.py --text x --dry-run     # 只打印报文，不发

环境变量（命令行参数优先）：
    FEISHU_WEBHOOK  群机器人 webhook 地址
    FEISHU_SECRET   群机器人「签名校验」密钥（没开签名校验就不用给）

退出码：0 发送成功 / 1 飞书返回错误 / 2 参数或网络失败
"""
import argparse
import base64
import hashlib
import hmac
import json
import os
import sys
import time
import urllib.error
import urllib.request


def gen_sign(timestamp: str, secret: str) -> str:
    string_to_sign = f"{timestamp}\n{secret}"
    digest = hmac.new(string_to_sign.encode("utf-8"), b"", digestmod=hashlib.sha256).digest()
    return base64.b64encode(digest).decode("utf-8")


def build_payload(text: str, title: str | None, link: str | None, msg_type: str,
                  secret: str | None, timestamp: str) -> dict:
    if msg_type == "card":
        elements: list[dict] = [{"tag": "div", "text": {"tag": "lark_md", "content": text}}]
        if link:
            elements.append({"tag": "action", "actions": [{
                "tag": "button", "text": {"tag": "plain_text", "content": "打开"},
                "type": "primary", "multi_url": {"url": link, "pc_url": "", "android_url": "", "ios_url": ""},
            }]})
        payload: dict = {
            "msg_type": "interactive",
            "card": {
                "config": {"wide_screen_mode": True},
                "header": {"title": {"tag": "plain_text", "content": title or "通知"}, "template": "blue"},
                "elements": elements,
            },
        }
    else:
        payload = {"msg_type": "text", "content": {"text": text}}
    if secret:
        payload["timestamp"] = timestamp
        payload["sign"] = gen_sign(timestamp, secret)
    return payload


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="发消息到飞书群自定义机器人")
    parser.add_argument("--webhook", default=os.environ.get("FEISHU_WEBHOOK", ""))
    parser.add_argument("--secret", default=os.environ.get("FEISHU_SECRET", ""))
    parser.add_argument("--text", default="")
    parser.add_argument("--stdin", action="store_true", help="从标准输入读正文")
    parser.add_argument("--title", default="", help="卡片标题（配合 --msg-type card）")
    parser.add_argument("--link", default="", help="卡片上的按钮链接")
    parser.add_argument("--msg-type", choices=("text", "card"), default="text")
    parser.add_argument("--dry-run", action="store_true", help="只打印报文，不发送")
    args = parser.parse_args(argv)

    text = sys.stdin.read() if args.stdin else args.text
    text = text.strip()
    if not text:
        print("正文为空：给 --text 或 --stdin", file=sys.stderr)
        return 2

    timestamp = str(int(time.time()))
    payload = build_payload(text, args.title or None, args.link or None, args.msg_type,
                            args.secret or None, timestamp)
    body = json.dumps(payload, ensure_ascii=False).encode("utf-8")

    if args.dry_run:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0

    if not args.webhook:
        print("缺少 webhook 地址：设 FEISHU_WEBHOOK 或给 --webhook", file=sys.stderr)
        return 2

    request = urllib.request.Request(args.webhook, data=body, method="POST",
                                     headers={"Content-Type": "application/json; charset=utf-8"})
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            result = json.loads(response.read().decode("utf-8") or "{}")
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as error:
        print(f"发送失败：{error}", file=sys.stderr)
        return 2

    code = result.get("code", result.get("StatusCode", -1))
    if code not in (0, None) and str(code) != "0":
        print(f"飞书返回错误：{json.dumps(result, ensure_ascii=False)}", file=sys.stderr)
        return 1
    print(f"已发送：{json.dumps(result, ensure_ascii=False)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
