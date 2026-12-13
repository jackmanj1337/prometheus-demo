"""Check the browser version in a real browser: python check_browser.py [--browser msedge]

Build it first with build.py web. This needs Chrome or Edge, and the package in
tests/browser/requirements.txt. Screenshots and saved logs go into out/browser/.
"""
import argparse
import json
import shutil
import sys
import threading
import time
from contextlib import contextmanager
from pathlib import Path

from playwright.sync_api import sync_playwright

from measure import memory
from run import PROJECT
from serve import WEB, make_server

KIT = PROJECT.parent.parent / "milestone-0"
OUT = PROJECT / "out" / "browser"
SCRIPTS = {script["id"]: script for script in json.loads((KIT / "action-scripts.json").read_text(encoding="utf-8"))}
NAMES = {unit["id"]: unit["name"] for unit in json.loads((KIT / "reference-battle.json").read_text(encoding="utf-8"))["units"]}
WIN = "FULL_win_from_start"
# These test refusals. The app offers no way to make those moves.
REFUSALS = {"A2_ineligible_rejected", "R8_rejections"}

DESKTOP = {"viewport": {"width": 1280, "height": 800}}
SMALL = {"viewport": {"width": 844, "height": 390}}
PHONE = SMALL | {"device_scale_factor": 3, "has_touch": True, "is_mobile": True}
UPRIGHT = PHONE | {"viewport": {"width": 390, "height": 844}}

# A controller that exists only in the page. The game reads it as it would a real one.
PRETEND_CONTROLLER = """
const pad = {id: 'Xbox 360 Controller (XInput STANDARD GAMEPAD)', index: 0, connected: true, mapping: 'standard',
  axes: [0, 0, 0, 0], buttons: Array.from({length: 17}, () => ({pressed: false, touched: false, value: 0})), timestamp: 0};
navigator.getGamepads = () => [pad, null, null, null];
window.pretendPress = (button, down) => {
  pad.buttons[button] = {pressed: down, touched: down, value: down ? 1 : 0};
  pad.timestamp = performance.now();
};
window.addEventListener('load', () => setTimeout(() => {
  const event = new Event('gamepadconnected');
  event.gamepad = pad;
  window.dispatchEvent(event);
}, 0));
"""
PAD = {"accept": 0, "back": 1, "End turn": 2, "Menu": 9, "up": 12, "down": 13, "left": 14, "right": 15}
KEYS = {"accept": "Enter", "back": "Escape", "End turn": "e", "Menu": "m", "up": "ArrowUp", "down": "ArrowDown", "left": "ArrowLeft", "right": "ArrowRight"}


def expected(name):
    return json.loads((KIT / "expected" / f"{name}.json").read_text(encoding="utf-8"))


class Game:
    """Plays in one page, through the browser's own events. It looks only at what the page reports."""

    def __init__(self, page, device="mouse"):
        self.page = page
        self.device = device
        self.errors = []
        page.on("pageerror", lambda error: self.errors.append(str(error)))
        page.on("console", lambda message: self.errors.append(message.text) if message.type == "error" else None)

    def open(self, address, query="", play=True):
        self.page.goto(f"{address}/?report&{query}")
        self.page.wait_for_function("window.prometheusReport !== undefined", timeout=60000)
        self.settle()
        if play:
            self.press("Play")

    def report(self):
        return json.loads(self.page.evaluate("window.prometheusReport"))

    def settle(self, frames=3):
        """Wait until the game has drawn a few more frames and nothing is being shown."""
        start = self.report()["frame"]
        for _ in range(3000):
            now = self.report()
            if now["frame"] >= start + frames and not now.get("watching"):
                return now
            self.page.wait_for_timeout(15)
        raise AssertionError("the game stopped answering")

    def point(self, at):
        if self.device == "touch":
            self.page.touchscreen.tap(*at)
        else:
            self.page.mouse.click(*at)
        self.settle()

    def key(self, name):
        if self.device == "controller":
            for down in (True, False):
                self.page.evaluate("([button, down]) => pretendPress(button, down)", [PAD[name], down])
                self.settle(2)
        else:
            self.page.keyboard.press(KEYS[name], delay=40)
            self.settle()

    def press(self, title):
        buttons = self.settle()["buttons"]
        assert title in buttons, f"no button called {title}, only {list(buttons)}"
        if self.device in ("mouse", "touch"):
            return self.point(buttons[title])
        # The first button has the focus. The others come after it, in order.
        if title in ("End turn", "Menu"):
            return self.key(title)
        places = [name for name in buttons if name not in ("End turn", "Menu")]
        if title == "Play":
            places = ["Play"]
        here, there = buttons[places[0]], buttons[title]
        rows = sorted({round(at[1]) for name, at in buttons.items() if name in places and here[1] - 1 <= at[1] <= there[1] + 1})
        for _ in rows[1:]:
            self.key("down")
        if there[0] > here[0] + 50:
            self.key("right")
        self.key("accept")

    def choose(self, tile):
        report = self.settle()
        if self.device in ("mouse", "touch"):
            return self.point(report["tiles"]["%d,%d" % tuple(tile)])
        for _ in range(40):
            across, down = (there - here for there, here in zip(tile, self.report()["cursor"]))
            if across or down:
                self.key(("right" if across > 0 else "left") if across else ("down" if down > 0 else "up"))
            else:
                return self.key("accept")
        raise AssertionError(f"the cursor never reached {tile}")

    def tile_of(self, unit, setup):
        """Where a unit stands, worked out from the log."""
        pack = json.loads((KIT / "reference-battle.json").read_text(encoding="utf-8"))
        tile = next(entry["tile"] for entry in pack["units"] if entry["id"] == unit)
        tile = setup.get("units", {}).get(unit, {}).get("tile", tile)
        for event in self.report()["output"]["log"]:
            if event["event"] == "action" and event["unit"] == unit:
                tile = event["to"]
        return tile

    def act(self, action, setup={}, hesitate=False):
        if action["do"] == "end_phase":
            self.press("End turn")
            if "End turn now" in self.report()["buttons"]:
                self.press("End turn now")
            return
        self.choose(self.tile_of(action["unit"], setup))
        self.choose(action["to"])
        if action["do"] != "attack":
            return self.press({"wait": "Wait here", "seize": "Seize"}[action["do"]])
        attack = f"Attack {NAMES[action['target']]}…"
        if hesitate:
            self.press(attack)
            self.press("Back")
            self.press("Cancel move")
            self.choose(action["to"])
        self.press(attack)
        self.press("Attack!")

    def saved_log(self, name):
        with self.page.expect_download() as download:
            self.press("Save log")
        path = OUT / f"{name}.json"
        download.value.save_as(path)
        return json.loads(path.read_text(encoding="utf-8"))

    def picture(self, name):
        self.page.screenshot(path=OUT / f"{name}.png")

    def set_speed(self, speed="Instant"):
        self.press("Menu")
        for _ in range(4):
            if f"Speed: {speed}" in self.report()["buttons"]:
                break
            self.press(next(title for title in self.report()["buttons"] if title.startswith("Speed")))
        self.press("Continue")


class Checks:
    def __init__(self, browser, address):
        self.browser = browser
        self.address = address

    @contextmanager
    def game(self, look=DESKTOP, device="mouse"):
        context = self.browser.new_context(**look)
        if device == "controller":
            context.add_init_script(PRETEND_CONTROLLER)
        game = Game(context.new_page(), device)
        yield game
        assert not game.errors, game.errors
        context.close()

    def all_18_logs_run_in_the_browser(self):
        with self.game() as game:
            game.open(self.address, play=False)
            logs = json.loads(game.page.evaluate("window.prometheusLogs"))
            (OUT / "scripts").mkdir()
            for name, log in logs.items():
                (OUT / "scripts" / f"{name}.json").write_text(json.dumps(log), encoding="utf-8")
            assert sorted(logs) == sorted(SCRIPTS)
            wrong = [name for name in logs if logs[name] != expected(name)]
            assert not wrong, wrong

    def download_start_and_memory(self):
        """A first visit, then a second one in the same profile. Prints what it measures."""
        browser = self.browser.browser_type.launch(channel=self.channel)
        context = browser.new_context(**DESKTOP)
        for visit in ("first visit", "second visit"):
            page = context.new_page()
            received = []
            network = context.new_cdp_session(page)
            network.send("Network.enable")
            network.on("Network.loadingFinished", lambda event: received.append(event["encodedDataLength"]))
            started = time.monotonic()
            page.goto(f"{self.address}/?report&seed=329")
            page.wait_for_function("window.prometheusReport !== undefined", timeout=60000)
            seconds = time.monotonic() - started
            page.wait_for_function("window.prometheusOffline === true", timeout=60000)
            page.wait_for_timeout(5000)
            processes = browser.new_browser_cdp_session().send("SystemInfo.getProcessInfo")["processInfo"]
            pages = [memory(process["id"])[1] for process in processes if process["type"] == "renderer"]
            print(f"     {visit}: {sum(received) / 1e6:.1f} MB received, first screen after {seconds:.1f} s, "
                  f"the page's process holds {max(pages):.0f} MB")
            page.close()
        browser.close()

    def win(self, look, device, name):
        with self.game(look, device) as game:
            game.open(self.address, f"seed={SCRIPTS[WIN]['seed']}")
            if device in ("mouse", "touch"):
                game.set_speed()
            for number, action in enumerate(SCRIPTS[WIN]["actions"]):
                game.act(action, hesitate=True)
                if number == 2:
                    game.picture(f"{name}-turn-1")
            game.picture(f"{name}-won")
            assert game.saved_log(name) == expected(WIN)

    def win_by_mouse_at_1280_by_800(self):
        self.win(DESKTOP, "mouse", "mouse")

    def win_by_touch_on_a_phone_sized_screen(self):
        self.win(PHONE, "touch", "touch")

    def win_by_keyboard_at_844_by_390(self):
        self.win(SMALL, "keyboard", "keyboard")

    def win_by_a_pretend_controller(self):
        self.win(DESKTOP, "controller", "controller")

    def other_scripts_by_mouse(self):
        for name, script in SCRIPTS.items():
            if name in REFUSALS | {WIN}:
                continue
            with self.game(SMALL) as game:
                start = f"start={name}&" if "setup" in script else ""
                game.open(self.address, f"{start}seed={script['seed']}")
                game.set_speed()
                for action in script["actions"]:
                    game.act(action, script.get("setup", {}))
                assert game.report()["output"] == expected(name), name

    def every_state_is_pictured(self):
        for look, size in ((DESKTOP, "1280x800"), (PHONE, "844x390"), (UPRIGHT, "390x844")):
            with self.game(look, "mouse" if look is DESKTOP else "touch") as game:
                game.open(self.address, "seed=329", play=False)
                game.picture(f"{size}-1-first-screen")
                game.press("Play")
                game.picture(f"{size}-2-start")
                game.choose([1, 6])
                game.picture(f"{size}-3-tiles")
                game.choose([3, 4])
                game.picture(f"{size}-4-actions")
                game.press("Attack Lancer…")
                game.picture(f"{size}-5-forecast")
                game.press("Back")
                game.press("Cancel move")
                for skin in ("Default", "Alternate"):
                    game.press("Menu")
                    game.press(f"Skin: {skin}")
                    game.picture(f"{size}-6-menu-after-{skin.lower()}")
                    game.press("Continue")
                    game.picture(f"{size}-7-skin-after-{skin.lower()}")

    def packs_are_picked_from_the_device(self):
        with self.game() as game:
            game.open(self.address, play=False)
            answers = json.loads((KIT / "broken-packs" / "expected.json").read_text(encoding="utf-8"))
            for name, answer in answers.items():
                with game.page.expect_file_chooser() as chooser:
                    game.press("Open pack…")
                chooser.value.set_files(KIT / "broken-packs" / name)
                problem = answer["problems"][0]
                self.shows_soon(game, f"({problem['code']} at {problem['at'] or '/'})")
            edited = json.loads((KIT / "reference-battle.json").read_text(encoding="utf-8")) | {"name": "Ünusual 戦 battle"}
            path = OUT / "edited.json"
            path.write_text(json.dumps(edited, ensure_ascii=False), encoding="utf-8")
            with game.page.expect_file_chooser() as chooser:
                game.press("Open pack…")
            chooser.value.set_files(path)
            self.shows_soon(game, f"{edited['name']} (edited.json)")
            game.picture("picked-pack")
            game.press("Play")

    def drop_down_lists_and_turning_the_phone(self):
        with self.game(PHONE, "touch") as game:
            game.open(self.address, play=False)
            game.press("Default")
            game.picture("list-skins")
            x, y = game.report()["buttons"]["Default"]
            game.point([x, y + 90])
            buttons = game.report()["buttons"]
            assert "Alternate" in buttons, f"tapping the second skin gave {list(buttons)}"
            game.press("The beginning")
            game.picture("list-starts")
            game.point([x, 250])
            assert "The beginning" not in game.report()["buttons"], "tapping a starting state chose nothing"
            game.press("Play")
            game.page.set_viewport_size({"width": 390, "height": 844})
            game.page.wait_for_timeout(300)
            game.picture("upright-battle")
            game.press("Menu")
            game.picture("upright-menu")
            game.press("Leave battle")
            game.press("Leave battle")
            game.picture("upright-first-screen")

    def offline_and_after_a_restart(self):
        """Play online once, close, lose the connection, open again, continue and win."""
        profile = OUT / "profile"
        chromium, channel = self.browser.browser_type, self.channel
        actions = SCRIPTS[WIN]["actions"]
        for online in (True, False):
            context = chromium.launch_persistent_context(profile, channel=channel, accept_downloads=True, **PHONE)
            context.set_offline(not online)
            game = Game(context.pages[0], "touch")
            if online:
                game.open(self.address, "seed=329")
                game.set_speed()
                for action in actions[:6]:
                    game.act(action)
                game.page.wait_for_function("window.prometheusOffline === true", timeout=60000)
                before = game.report()["output"]
                # Godot writes to the browser's storage a moment after the file.
                game.page.wait_for_timeout(1000)
            else:
                self.server.shutdown()
                self.server.server_close()  # Nothing at all to connect to.
                game.open(self.address, play=False)
                game.picture("offline-first-screen")
                self.shows_soon(game, "Ready to play offline")
                game.press("Continue battle")
                assert game.report()["output"] == before, "the battle was not kept"
                game.set_speed()
                for action in actions[6:]:
                    game.act(action)
                assert game.saved_log("offline") == expected(WIN)
            assert not game.errors, game.errors
            context.close()

    @staticmethod
    def shows_soon(game, wanted):
        for _ in range(50):
            if any(wanted in text for text in game.report()["texts"]):
                return
            game.page.wait_for_timeout(100)
        raise AssertionError(f"\"{wanted}\" is not shown, only {game.report()['texts']}")


# The last one stops the server.
ORDER = [
    Checks.all_18_logs_run_in_the_browser,
    Checks.download_start_and_memory,
    Checks.win_by_mouse_at_1280_by_800,
    Checks.win_by_touch_on_a_phone_sized_screen,
    Checks.win_by_keyboard_at_844_by_390,
    Checks.win_by_a_pretend_controller,
    Checks.other_scripts_by_mouse,
    Checks.every_state_is_pictured,
    Checks.packs_are_picked_from_the_device,
    Checks.drop_down_lists_and_turning_the_phone,
    Checks.offline_and_after_a_restart,
]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--browser", default="chrome", choices=["chrome", "msedge"])
    parser.add_argument("--only", default="", help="run only the checks with this word in their name")
    args = parser.parse_args()
    sys.stdout.reconfigure(line_buffering=True, encoding="utf-8")
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    server = make_server(0)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    failed = 0
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(channel=args.browser)
        checks = Checks(browser, f"http://localhost:{server.server_port}")
        checks.channel, checks.server = args.browser, server
        print(f"{args.browser} {browser.version}")
        for check in ORDER:
            if args.only not in check.__name__:
                continue
            started = time.monotonic()
            try:
                check(checks)
                result = "ok  "
            except Exception as error:
                failed += 1
                result = "FAIL"
                print(f"{type(error).__name__}: {str(error)[:1500]}")
            print(f"{result} {check.__name__.replace('_', ' ')}, {time.monotonic() - started:.0f} s")
        browser.close()
    server.shutdown()
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
