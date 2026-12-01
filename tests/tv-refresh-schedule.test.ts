import { describe, expect, test } from "bun:test";
import { mkdtempSync, writeFileSync } from "fs";
import { tmpdir } from "os";
import { join } from "path";
import { isDue, nextState, readState, writeState } from "../src/tv-refresh-schedule";

const boot = new Date("2026-12-01T13:00:00Z");
const minutesAfter = (start: Date, iso: string) => (Date.parse(iso) - start.getTime()) / 60_000;

describe("TV refresh schedule", () => {
  test("checks when no schedule exists", () => {
    expect(isDue(null, new Date("2026-12-01T14:00:00Z"), boot)).toBe(true);
  });

  test("skips until the next check time, then checks", () => {
    const state = nextState(true, new Date("2026-12-01T14:00:00Z"), 0.5); // next at 14:45
    expect(isDue(state, new Date("2026-12-01T14:44:00Z"), boot)).toBe(false);
    expect(isDue(state, new Date("2026-12-01T14:45:00Z"), boot)).toBe(true);
  });

  test("checks on the first wake after a boot even before the next check time", () => {
    const state = nextState(false, new Date("2026-12-01T12:30:00Z"), 0); // checked before boot
    expect(isDue(state, new Date("2026-12-01T13:05:00Z"), boot)).toBe(true);
  });

  test("TV found: next check 30 to 60 minutes out", () => {
    const now = new Date("2026-12-01T14:00:00Z");
    expect(minutesAfter(now, nextState(true, now, 0).nextCheckAt)).toBe(30);
    expect(minutesAfter(now, nextState(true, now, 0.999).nextCheckAt)).toBeCloseTo(59.97, 1);
    expect(nextState(true, now, 0).lastResult).toBe("found");
  });

  test("TV not found: next check 120 minutes out, no jitter", () => {
    const now = new Date("2026-12-01T14:00:00Z");
    expect(minutesAfter(now, nextState(false, now, 0).nextCheckAt)).toBe(120);
    expect(minutesAfter(now, nextState(false, now, 0.9).nextCheckAt)).toBe(120);
    expect(nextState(false, now, 0).lastResult).toBe("not-found");
  });

  test("round-trips through the schedule file and rejects a malformed one", () => {
    const dir = mkdtempSync(join(tmpdir(), "aeo-kvm-schedule-"));
    const file = join(dir, "tv-refresh-schedule.json");
    expect(readState(file)).toBe(null);
    const state = nextState(true, new Date("2026-12-01T14:00:00Z"), 0.25);
    writeState(state, file);
    expect(readState(file)).toEqual(state);
    writeFileSync(file, JSON.stringify({ lastCheckAt: "yesterday" }));
    expect(() => readState(file)).toThrow("Invalid TV refresh schedule");
  });
});
