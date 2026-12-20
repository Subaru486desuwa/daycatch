"""插件的测试：AstrBot 是假的，不联网，不连 QQ。运行：python3 server/test_plugin.py"""
import asyncio
import json
import sys
import tempfile
import types
import unittest
from pathlib import Path


def fake_module(name, **contents):
    sys.modules[name] = types.ModuleType(name)
    vars(sys.modules[name]).update(contents)


class Quiet:
    def warning(self, *_): pass
    def exception(self, *_): pass


class MessageChain:
    def message(self, text):
        self.text = text
        return self

    def use_markdown(self, use):
        self.markdown = use
        return self


class Star:
    def __init__(self, context):
        self.context = context


class Filter:
    EventMessageType = types.SimpleNamespace(PRIVATE_MESSAGE=1)

    @staticmethod
    def event_message_type(_):
        return lambda function: function


data_path = types.SimpleNamespace(value="")
for parent in ["astrbot", "astrbot.core", "astrbot.core.utils"]:
    fake_module(parent)
fake_module("astrbot.api", logger=Quiet())
fake_module("astrbot.api.event", AstrMessageEvent=object, MessageChain=MessageChain, filter=Filter)
fake_module("astrbot.api.star", Context=object, Star=Star)
fake_module("astrbot.core.utils.astrbot_path", get_astrbot_data_path=lambda: data_path.value)

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent / "astrbot_plugin_daycatch"))
import main  # noqa: E402


class Context:
    """记下发了什么；fail 返回原因时就发不出去"""

    def __init__(self):
        self.sent = []
        self.fail = lambda text: None
        self.has_bot = True

    async def send_message(self, to, chain):
        assert chain.markdown is False
        if not self.has_bot:
            return False
        if reason := self.fail(chain.text):
            raise RuntimeError(reason)
        self.sent.append((to, chain.text))
        return True


class Event:
    def __init__(self, who, text):
        self.unified_msg_origin = who
        self.message_str = text
        self.stopped = False

    def plain_result(self, text):
        return text

    def stop_event(self):
        self.stopped = True


class PluginTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        data_path.value = folder.name
        self.folder = Path(folder.name) / "daycatch"
        self.folder.mkdir()
        self.context = Context()
        self.restart()

    def restart(self):
        self.plugin = main.DaycatchReminder(self.context)
        self.plugin.state.update(self.plugin._read("state.json"))

    def alerts(self, *pairs):
        alerts = [{"at": at, "text": text} for at, text in pairs]
        (self.folder / "alerts.json").write_text(json.dumps({"alerts": alerts}), "utf-8")

    def tick(self, now):
        asyncio.run(self.plugin._tick(now))

    def say(self, who, text):
        async def replies():
            return [reply async for reply in self.plugin.bind(event)]

        event = Event(who, text)
        return asyncio.run(replies()), event.stopped

    def state(self):
        return json.loads((self.folder / "state.json").read_text("utf-8"))

    def texts(self):
        return [text for _, text in self.context.sent]

    def test_sends_nothing_before_binding(self):
        self.alerts((1000, "组会"))
        self.tick(1000)
        self.assertEqual(self.context.sent, [])
        self.assertIsNone(self.state()["to"])
        self.assertEqual(self.state()["alive"], 1000)

    def test_first_one_binds_and_others_cannot_take_over(self):
        self.assertEqual(self.say("我", "今天天气怎么样"), ([], False))
        self.assertIsNone(self.plugin.state["to"])
        self.assertEqual(self.say("我", " /绑定提醒 "), (["绑定好了，以后 Daycatch 的提醒会发到这里。"], True))
        self.assertEqual(self.say("别人", "绑定提醒"), (["已经绑定了另一个对话。"], True))
        self.assertEqual(self.state()["to"], "我")

    def test_sends_once_even_after_restart(self):
        self.say("我", "绑定提醒")
        self.alerts((1000, "组会"), (1010, "交报告"))
        self.tick(999)
        self.assertEqual(self.context.sent, [])
        self.tick(1002)
        self.tick(1007)
        self.assertEqual(self.context.sent, [("我", "组会")])
        self.restart()
        self.tick(1012)
        self.assertEqual(self.texts(), ["组会", "交报告"])

    def test_skips_what_is_too_late(self):
        self.say("我", "绑定提醒")
        self.alerts((1000, "太晚的"), (1500, "晚一点的"))
        self.tick(1000 + main.LATE)
        self.assertEqual(self.texts(), ["晚一点的"])

    def test_follows_changes_made_before_time(self):
        self.say("我", "绑定提醒")
        self.alerts((1000, "取消的"), (1000, "改期的"))
        self.tick(900)
        self.alerts((2000, "改期的"))
        self.tick(1001)
        self.assertEqual(self.context.sent, [])
        self.tick(2001)
        self.assertEqual(self.texts(), ["改期的"])

    def test_failure_is_reported_and_retried_without_blocking_others(self):
        self.say("我", "绑定提醒")
        self.alerts((1000, "发不出去的"), (1001, "正常的"))
        self.context.fail = lambda text: "网络断了" if text == "发不出去的" else None
        self.tick(1000)
        self.assertEqual(self.state()["error"], "网络断了")
        self.tick(1001)
        self.assertEqual(self.texts(), ["正常的"])
        self.context.fail = lambda text: None
        self.tick(1000 + main.RETRY - 1)
        self.assertEqual(self.texts(), ["正常的"])
        self.tick(1000 + main.RETRY)
        self.assertEqual(self.texts(), ["正常的", "发不出去的"])
        self.assertIsNone(self.state()["error"])

    def test_reports_missing_bot(self):
        self.say("我", "绑定提醒")
        self.alerts((1000, "组会"))
        self.context.has_bot = False
        self.tick(1000)
        self.assertIn("找不到绑定的机器人", self.state()["error"])

    def test_rewrites_links_that_qq_refuses(self):
        self.say("我", "绑定提醒")
        self.alerts((1000, "看 openreview.net 的评审\n12月20日"))
        self.context.fail = lambda text: "url 未报备" if "openreview.net" in text else None
        self.tick(1000)
        self.assertEqual(self.texts(), ["看 openreview．net 的评审\n12月20日"])
        self.assertIsNone(self.state()["error"])

    def test_ignores_broken_files(self):
        self.say("我", "绑定提醒")
        (self.folder / "alerts.json").write_text('{"alerts": [{"at": 10', "utf-8")
        self.tick(1000)
        (self.folder / "state.json").write_text("坏了", "utf-8")
        self.restart()
        self.tick(1000)
        self.assertEqual(self.context.sent, [])

    def test_loop_survives_errors_and_stops(self):
        async def run():
            ticks = []

            async def broken(now):
                ticks.append(now)
                raise ValueError("坏数据")

            self.plugin._tick = broken
            await self.plugin.initialize()
            await asyncio.sleep(0.1)
            await self.plugin.terminate()
            count = len(ticks)
            await asyncio.sleep(0.05)
            return count, len(ticks)

        main.TICK = 0.01
        before, after = asyncio.run(run())
        self.assertGreater(before, 2)
        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
