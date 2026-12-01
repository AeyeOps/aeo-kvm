import { dirname, join } from "path";
import { homedir } from "os";

// Config directory (cross-platform)
// Windows: same directory as the executable
// Linux/macOS: ~/.config/aeo-kvm
export function getConfigDir(): string {
  if (process.platform === "win32") {
    return dirname(process.execPath);
  }
  return join(homedir(), ".config", "aeo-kvm");
}
