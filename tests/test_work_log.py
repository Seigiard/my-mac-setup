"""The work log keeps the user's own note text, and rebuilds a day only while its week is open."""

import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "home/private_dot_agents/skills/work-log/scripts"))

import ledger
import vault_write

TAG = "card/log/day"


def session(sid, started, last):
    return {"session_id": sid, "conversation_kind": "main", "started_at": started, "last_at": last}


class ReaderVerdict(unittest.TestCase):
    def test_partial_output_from_a_failed_reader_is_not_a_verdict(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            draft = folder / "draft.md"
            draft.write_text("A synthetic draft")
            reader = folder / "pi-reader"
            reader.write_text("#!/bin/sh\ncat >/dev/null\necho 'ПРОБЕЛОВ НЕТ'\nexit $READER_EXIT\n")
            reader.chmod(0o700)
            cmd = [sys.executable, "-I", ROOT / "home/private_dot_agents/skills/work-log/scripts/readers.py", draft, "day"]
            env = dict(os.environ, PATH=directory + os.pathsep + os.environ["PATH"])
            for code, expected, suffix in [(0, 0, ""), (1, 4, "; NO VERDICT from Sol")]:
                with self.subTest(code=code):
                    result = subprocess.run(cmd, env=dict(env, READER_EXIT=str(code)), capture_output=True, text=True, check=False)
                    self.assertEqual(result.returncode, expected, result.stderr)
                    self.assertEqual(result.stdout, f"draft.md.readers.txt: 0 places{suffix}\n")


class NoteWriting(unittest.TestCase):
    def setUp(self):
        self.note = Path(tempfile.mkdtemp()) / "2026-12-14.md"

    def test_a_second_write_replaces_the_log_and_keeps_the_users_text(self):
        # given
        self.note.write_text(
            "# 2026-12-14\n\n## План\nмои планы\n\n"
            "<!-- work-log:start -->\nстарый журнал\n<!-- work-log:end -->\n\n"
            "--------\n> мой подвал\n"
        )
        # when
        vault_write.write("новый журнал\n", self.note, "2026-12-14", TAG)
        # then
        self.assertEqual(
            self.note.read_text(),
            "# 2026-12-14\n\n## План\nмои планы\n\n"
            "<!-- work-log:start -->\nновый журнал\n<!-- work-log:end -->\n\n"
            "--------\n> мой подвал\n",
        )

    def test_the_first_write_goes_above_the_footer_and_keeps_the_users_text(self):
        # given
        self.note.write_text("# 2026-12-14\n\n## Дневник\nмой день\n\n--------\n> мой подвал\n")
        # when
        vault_write.write("журнал\n", self.note, "2026-12-14", TAG)
        # then
        self.assertEqual(
            self.note.read_text(),
            "# 2026-12-14\n\n## Дневник\nмой день\n\n<!-- work-log:start -->\nжурнал\n<!-- work-log:end -->\n\n--------\n> мой подвал\n",
        )

    def test_a_published_note_is_refused_and_left_as_it_was(self):
        # given
        published = "---\ndg-publish: true\n---\n# Заметка\n\n<!-- work-log:start -->\nстарый журнал\n<!-- work-log:end -->\n"
        self.note.write_text(published)
        # when
        with self.assertRaises(vault_write.Refused):
            vault_write.write("новый журнал\n", self.note, "2026-12-14", TAG)
        # then
        self.assertEqual(self.note.read_text(), published)

    def test_a_note_with_two_log_blocks_is_refused_and_left_as_it_was(self):
        # given
        doubled = (
            "<!-- work-log:start -->\nпервый\n<!-- work-log:end -->\n\nмой текст\n\n"
            "<!-- work-log:start -->\nвторой\n<!-- work-log:end -->\n"
        )
        self.note.write_text(doubled)
        # when
        with self.assertRaises(vault_write.Refused):
            vault_write.write("новый журнал\n", self.note, "2026-12-14", TAG)
        # then
        self.assertEqual(self.note.read_text(), doubled)

    def test_a_section_that_carries_a_log_marker_is_refused_and_the_note_left_as_it_was(self):
        # given
        before = "# 2026-12-14\n\n<!-- work-log:start -->\nстарый журнал\n<!-- work-log:end -->\n"
        self.note.write_text(before)
        # when
        with self.assertRaises(vault_write.Refused):
            vault_write.write("текст\n<!-- work-log:end -->\nхвост\n", self.note, "2026-12-14", TAG)
        # then
        self.assertEqual(self.note.read_text(), before)

    def test_a_log_that_names_the_publish_property_can_still_be_replaced(self):
        # given
        self.note.write_text("# 2026-12-14\n\n<!-- work-log:start -->\nправил dg-publish в шаблоне\n<!-- work-log:end -->\n")
        # when
        vault_write.write("новый журнал\n", self.note, "2026-12-14", TAG)
        # then
        self.assertEqual(self.note.read_text(), "# 2026-12-14\n\n<!-- work-log:start -->\nновый журнал\n<!-- work-log:end -->\n")

    def test_a_start_marker_without_its_end_is_refused_and_the_note_left_as_it_was(self):
        # given
        broken = "<!-- work-log:start -->\n\nмой текст\n\n<!-- work-log:start -->\nжурнал\n<!-- work-log:end -->\n"
        self.note.write_text(broken)
        # when
        with self.assertRaises(vault_write.Refused):
            vault_write.write("новый журнал\n", self.note, "2026-12-14", TAG)
        # then
        self.assertEqual(self.note.read_text(), broken)


class Planning(unittest.TestCase):
    """Monday 2026-12-07 opens week W50; Monday 2026-11-30 opens W49, the week that holds 1 December."""

    def setUp(self):
        # Midday UTC falls inside 8 December local time on the machines and runners this suite uses.
        self.early = session("early", "2026-12-08T12:00:00Z", "2026-12-08T12:30:00Z")
        self.late = session("late", "2026-12-08T13:00:00Z", "2026-12-08T13:30:00Z")
        self.book = ledger.load(Path("/nonexistent/ledger.json"))
        self.book["start"] = "2026-12-08"
        ledger.mark_day(self.book, "2026-12-08", ledger.candidates([self.early], "2026-12-08"), "written")

    def test_a_day_with_a_new_session_is_due_again_while_its_week_is_open(self):
        # given
        rows = [self.early, self.late]
        # when
        due = ledger.plan(self.book, rows, "2026-12-09", "day")
        # then
        self.assertEqual(due, [("day", "2026-12-08")])

    def test_a_written_day_with_no_new_session_is_not_due(self):
        # given
        rows = [self.early]
        # when
        due = ledger.plan(self.book, rows, "2026-12-09", "day")
        # then
        self.assertEqual(due, [])

    def test_a_new_session_for_a_day_of_a_written_week_is_recorded_as_late(self):
        # given
        ledger.mark_week(self.book, "2026-12-07", "written")
        # when
        due = ledger.plan(self.book, [self.early, self.late], "2026-12-09", "day")
        # then
        self.assertEqual((due, self.book["late"]), ([], [{"day": "2026-12-08", "session": "late", "seen": "2026-12-09"}]))

    def test_an_ended_week_is_due_in_a_weekly_run_and_not_in_a_daily_run(self):
        # given
        book = dict(ledger.load(Path("/nonexistent/ledger.json")), start="2026-12-13")
        ledger.mark_day(book, "2026-12-13", {}, "written")
        # when
        plans = (ledger.plan(book, [], "2026-12-14", "week"), ledger.plan(book, [], "2026-12-14", "day"))
        # then
        self.assertEqual(plans, ([("week", "2026-12-07")], []))

    def test_a_month_waits_for_the_week_that_holds_its_last_day(self):
        # given: November 2026 ends on Monday the 30th, inside the week that ends on 6 December
        book = dict(ledger.load(Path("/nonexistent/ledger.json")), start="2026-11-01")
        for day in ledger.span("2026-11-01", "2026-12-06"):
            ledger.mark_day(book, day, {}, "written")
        for monday in ("2026-10-26", "2026-11-02", "2026-11-09", "2026-11-16", "2026-11-23"):
            ledger.mark_week(book, monday, "written")
        # when
        plans = (ledger.plan(book, [], "2026-12-01", "week"), ledger.plan(book, [], "2026-12-07", "week"))
        # then
        self.assertEqual(plans, ([], [("week", "2026-11-30"), ("month", "2026-11-30")]))

    def test_a_session_that_brings_the_day_no_text_makes_it_neither_due_nor_late(self):
        # given: an older session resumed days later spans the written day and has no message in it
        resumed = session("resumed", "2026-12-01T12:00:00Z", "2026-12-11T12:00:00Z")
        asked = []

        def brings_text(day, sid, known):
            asked.append((day, sid))
            return False

        # when
        plans = [ledger.plan(self.book, [self.early, resumed], "2026-12-12", "day", brings_text) for _ in range(2)]
        # then
        self.assertEqual(
            (plans[0][0], plans[1][0], self.book["late"], asked),
            (("day", "2026-12-09"), ("day", "2026-12-09"), [], [("2026-12-08", "resumed")]),
        )


class DayBounds(unittest.TestCase):
    def setUp(self):
        self.addCleanup(self.restore, os.environ.get("TZ"))
        os.environ["TZ"] = "Europe/Berlin"
        time.tzset()

    @staticmethod
    def restore(zone):
        if zone is None:
            os.environ.pop("TZ", None)
        else:
            os.environ["TZ"] = zone
        time.tzset()

    def test_the_day_the_clocks_go_forward_runs_from_midnight_to_midnight(self):
        # given: Berlin moves from UTC+1 to UTC+2 on 29 March 2026, so that day has 23 hours
        day = "2026-03-29"
        # when
        bounds = ledger.bounds(day)
        # then
        self.assertEqual(bounds, ("2026-03-28T23:00:00Z", "2026-03-29T22:00:00Z"))


if __name__ == "__main__":
    unittest.main()
