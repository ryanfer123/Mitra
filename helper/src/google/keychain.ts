/**
 * Keeps one secret, the Gmail refresh token, in the macOS Keychain with Apple's `security` tool.
 *
 * The token is written through the tool's standard input, never as a command-line argument, so other
 * programs can't see it in the list of running processes.
 */
import { execFile, spawn } from "node:child_process";
import type { SecretStore } from "./auth.ts";

const SERVICE = "app.mitra.google";
const ACCOUNT = "gmail";
const TOOL = "/usr/bin/security";
/** What a Google refresh token is made of. Anything else is refused, so nothing odd reaches the tool. */
const TOKEN = /^[\w\-./]{10,512}$/;

export function keychainSecret(): SecretStore {
  return {
    get: () => find(SERVICE),
    set: (value) =>
      new Promise((resolve, reject) => {
        if (value === undefined) {
          execFile(TOOL, ["delete-generic-password", "-s", SERVICE, "-a", ACCOUNT], { timeout: 5000 }, () => resolve());
          return;
        }
        if (!TOKEN.test(value)) return reject(new Error("unexpected token"));
        const tool = spawn(TOOL, ["-i"], { stdio: ["pipe", "ignore", "ignore"] });
        tool.on("error", reject);
        tool.on("close", (code) => (code === 0 ? resolve() : reject(new Error(`security exited ${code}`))));
        tool.stdin.end(`add-generic-password -U -s ${SERVICE} -a ${ACCOUNT} -w "${value}"\n`);
      }),
  };
}

function find(service: string): Promise<string | undefined> {
  return new Promise((resolve) => {
    execFile(TOOL, ["find-generic-password", "-s", service, "-a", ACCOUNT, "-w"], { timeout: 5000 }, (error, stdout) => {
      const value = `${stdout}`.trim();
      resolve(error || !TOKEN.test(value) ? undefined : value);
    });
  });
}
