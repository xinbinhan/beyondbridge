import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const source = readFileSync(new URL("./app.js", import.meta.url), "utf8");
const handler = source.slice(
  source.indexOf('  document.getElementById("svcStartBtn").onclick ='),
  source.indexOf("  async function executeStopService()"),
);
const applySettings = source.slice(
  source.indexOf("async function applySettings(btn)"),
  source.indexOf("async function refreshSnapshot("),
);

function setup(installed, fail = false) {
  const button = { disabled: false };
  const calls = [];
  const config = { room: "edited-room", token: "edited-secret" };
  const snapshot = { serviceInstalled: true, serviceRunning: true };
  const api = {
    async ApplyServiceConfigWithPool(payload, relays) {
      calls.push(["install", payload, relays]);
      if (fail) throw new Error("授权取消");
      return { snapshot, message: "安装完成" };
    },
    async ControlService(action) { calls.push(["control", action]); return snapshot; },
  };
  const context = vm.createContext({
    document: { getElementById: () => button },
    currentSnapshot: installed === null ? null : { serviceInstalled: installed },
    selectedHostRelayIds: ["selected-relay"],
    appApi: () => api,
    collectConfigFromForm: () => config,
    syncFormFromSnapshot: () => {},
    renderStatusOverview: () => {},
    showToast: (message, error) => calls.push(["toast", message, error]),
  });
  vm.runInContext(applySettings + handler, context);
  return { button, calls, config, context, snapshot };
}

test("first start installs using current form and selected relay nodes", async () => {
  const s = setup(false);
  await s.button.onclick({ currentTarget: s.button });
  assert.deepEqual(s.calls[0], ["install", s.config, ["selected-relay"]]);
  assert.equal(s.calls.some(c => c[0] === "control"), false);
  assert.equal(s.context.currentSnapshot, s.snapshot);
  assert.equal(s.button.disabled, false);
});

test("installed service starts without applying unsaved edits", async () => {
  const s = setup(true);
  await s.button.onclick({ currentTarget: s.button });
  assert.deepEqual(s.calls[0], ["control", "start"]);
  assert.equal(s.calls.some(c => c[0] === "install"), false);
});

test("cancelled authorization reports failure and permits retry", async () => {
  const s = setup(false, true);
  await s.button.onclick({ currentTarget: s.button });
  assert.equal(s.button.disabled, false);
  assert.equal(s.context.currentSnapshot.serviceInstalled, false);
  assert.match(s.calls.at(-1)[1], /授权取消/);
  assert.equal(s.calls.at(-1)[2], true);
});

test("start waits until dashboard state is available", async () => {
  const s = setup(null);
  await s.button.onclick({ currentTarget: s.button });
  assert.equal(s.calls.length, 0);
});
