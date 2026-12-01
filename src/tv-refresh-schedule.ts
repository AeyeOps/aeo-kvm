/**
 * Adaptive schedule for the TV address refresh.
 *
 * The macOS LaunchAgent com.aeo.kvm.refresh-tv wakes `aeo-kvm refresh-tv --if-due`
 * every 5 minutes; a wake that is not due exits before any network traffic or logging.
 * - TV found: next check after a random 30-60 minutes (jitter).
 * - TV not found (off or out of reach): next check after 120 minutes.
 * - The first wake after a boot always checks.
 *
 * Kept free of HID and TV imports so a skipped wake loads neither.
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "fs";
import { dirname, join } from "path";
import { uptime } from "os";
import { getConfigDir } from "./config-dir";

export const FOUND_MIN_MINUTES = 30;
export const FOUND_MAX_MINUTES = 60;
export const NOT_FOUND_MINUTES = 120;

export interface RefreshState {
  lastCheckAt: string;
  lastResult: "found" | "not-found";
  nextCheckAt: string;
}

export function scheduleFile(): string {
  return join(getConfigDir(), "tv-refresh-schedule.json");
}

export function isDue(state: RefreshState | null, now: Date, bootTime: Date): boolean {
  if (!state) return true;
  return now >= new Date(state.nextCheckAt) || new Date(state.lastCheckAt) < bootTime;
}

/** random is in [0, 1); it only spreads the found-TV interval across 30-60 minutes. */
export function nextState(found: boolean, now: Date, random: number): RefreshState {
  const minutes = found
    ? FOUND_MIN_MINUTES + random * (FOUND_MAX_MINUTES - FOUND_MIN_MINUTES)
    : NOT_FOUND_MINUTES;
  return {
    lastCheckAt: now.toISOString(),
    lastResult: found ? "found" : "not-found",
    nextCheckAt: new Date(now.getTime() + minutes * 60_000).toISOString(),
  };
}

export function readState(file: string = scheduleFile()): RefreshState | null {
  if (!existsSync(file)) return null;
  const state = JSON.parse(readFileSync(file, "utf-8"));
  if (
    typeof state?.lastCheckAt !== "string" ||
    typeof state?.nextCheckAt !== "string" ||
    Number.isNaN(Date.parse(state.lastCheckAt)) ||
    Number.isNaN(Date.parse(state.nextCheckAt))
  ) {
    throw new Error(`Invalid TV refresh schedule in ${file}`);
  }
  return state;
}

export function writeState(state: RefreshState, file: string = scheduleFile()): void {
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, JSON.stringify(state, null, 2));
}

export function bootTime(now: Date): Date {
  return new Date(now.getTime() - uptime() * 1000);
}
