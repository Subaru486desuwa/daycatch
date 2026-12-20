"""把 Mac 上的 Daycatch 同步过来的提醒按时发到 QQ。

Daycatch 通过 SSH 把接下来的提醒写进 data/daycatch/alerts.json：
    {"alerts": [{"at": 1766250000, "text": "组会\\n12月20日 周日 15:00 – 16:00"}]}
这里到点就发，并把进度写进同一个文件夹的 state.json，Daycatch 读它来显示有没有出错。
"""

import asyncio
import json
import re
import time
from pathlib import Path

from astrbot.api import logger
from astrbot.api.event import AstrMessageEvent, MessageChain, filter
from astrbot.api.star import Context, Star
from astrbot.core.utils.astrbot_path import get_astrbot_data_path

BIND = "绑定提醒"
TICK = 5
LATE = 15 * 60  # 晚了这么久就不补发了（比如服务器关过机）
RETRY = 60  # 没发出去的，隔这么久再试


class DaycatchReminder(Star):
    def __init__(self, context: Context):
        super().__init__(context)
        self.dir = Path(get_astrbot_data_path()) / "daycatch"
        self.state = {"to": None, "sent": [], "error": None, "alive": 0}
        self.retry_at = {}

    async def initialize(self):
        self.dir.mkdir(exist_ok=True)
        self.state.update(self._read("state.json"))
        self.task = asyncio.create_task(self._run())

    async def terminate(self):
        self.task.cancel()

    @filter.event_message_type(filter.EventMessageType.PRIVATE_MESSAGE)
    async def bind(self, event: AstrMessageEvent):
        """发「绑定提醒」，以后的提醒就发到这个对话"""
        if event.message_str.strip().lstrip("/") != BIND:
            return
        if self.state["to"] in (None, event.unified_msg_origin):
            self.state["to"] = event.unified_msg_origin
            self._save()
            yield event.plain_result("绑定好了，以后 Daycatch 的提醒会发到这里。")
        else:
            yield event.plain_result("已经绑定了另一个对话。")
        event.stop_event()

    async def _run(self):
        while True:
            try:
                await self._tick(time.time())
            except Exception:
                logger.exception("Daycatch 提醒出错了")
            await asyncio.sleep(TICK)

    async def _tick(self, now):
        if now - self.state["alive"] >= 60:  # 让 Daycatch 知道这里还在运行
            self.state["alive"] = int(now)
            self._save()
        if not self.state["to"]:
            return
        for alert in self._read("alerts.json").get("alerts", []):
            key = f"{alert['at']} {alert['text']}"
            if not now - LATE < alert["at"] <= now or key in self.state["sent"] or now < self.retry_at.get(key, 0):
                continue
            try:
                await self._send(alert["text"])
                self.state["sent"] = [*self.state["sent"], key][-200:]
                self.state["error"] = None
            except Exception as e:
                logger.warning(f"Daycatch 提醒没发出去：{e}")
                self.state["error"] = str(e) or type(e).__name__
                self.retry_at[key] = now + RETRY
            self._save()

    async def _send(self, text):
        try:
            await self._post(text)
        except Exception:
            # QQ 拒收带网址的消息：把中间的点换成全角，再试一次
            plain = re.sub(r"(?<=\w)\.(?=\w)", "．", text)
            if plain == text:
                raise
            await self._post(plain)

    async def _post(self, text):
        if not await self.context.send_message(self.state["to"], MessageChain().message(text).use_markdown(False)):
            raise RuntimeError("找不到绑定的机器人，可能已经停用或删掉了")

    def _read(self, name):
        try:
            return json.loads((self.dir / name).read_text("utf-8"))
        except (OSError, ValueError):
            return {}

    def _save(self):
        temp = self.dir / "state.tmp"
        temp.write_text(json.dumps(self.state, ensure_ascii=False), "utf-8")
        temp.replace(self.dir / "state.json")
