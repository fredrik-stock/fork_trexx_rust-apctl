// The channel scan grid: an AP's full scan as its label tells it, and a width its latest
// scan did not measure, dimmed with its own age.
import { expect, test } from "./demo";

test("the scan grid says where each AP's full scan is and dims widths measured earlier", async ({ page }) => {
  const now = Math.floor(Date.now() / 1000);
  const cell = (channel: number, width: number, ts: number) => ({ channel, width, utilization: 10, interference: -95, ts });
  const ap = (mac: string, name: string, extra: object) => ({
    mac,
    name,
    channel: 36,
    bw: 80,
    scanned_at: now - 120,
    scanning: false,
    full_scan: null,
    full_scan_refusal: null,
    ...extra,
  });
  await page.route("**/api/rf/spectrum?*", (route) =>
    route.fulfill({
      json: {
        band: "na",
        country: null,
        channels: [36, 40, 44, 48].map((channel) => ({ channel, allowed: true, dfs: false })),
        aps: [
          // Its 80 MHz row from the latest scan, its 20 MHz ones from two days before.
          ap("02:00:00:00:00:01", "Hall", {
            cells: [cell(36, 80, now - 120), ...[36, 40, 44, 48].map((ch) => cell(ch, 20, now - 2 * 86400))],
          }),
          ap("02:00:00:00:00:02", "Attic", {
            cells: [cell(36, 80, now - 120)],
            full_scan: { asked: now - 900, started: now - 890, results: now - 850, ended: null, state: "stuck" },
            full_scan_refusal: "scanning already",
          }),
          ap("02:00:00:00:00:03", "Porch", {
            cells: [],
            scanned_at: null,
            full_scan: { asked: now - 20, started: now - 10, results: null, ended: null, state: "scanning" },
            full_scan_refusal: "scanning already",
          }),
        ],
      },
    }),
  );
  await page.goto("/radios");
  await page.getByRole("button", { name: "Environment", exact: true }).click();
  const panel = page.locator(".panel").filter({ hasText: "Channel scan" });

  await expect(panel.getByRole("rowheader", { name: /Attic/ })).toContainText("full scan stuck: restart the AP");
  await expect(panel.getByRole("rowheader", { name: /Porch/ })).toContainText("scanning all widths…");
  await expect(panel.getByRole("rowheader", { name: /Hall/ })).toContainText("scanned 2m ago");
  // Hall's 20 MHz row is older than its latest scan: dimmed, with its age; its 80 MHz row is not.
  await expect(panel.locator("tr.scan-older")).toHaveCount(1);
  await expect(panel.locator("tr.scan-older")).toContainText("20 MHz · 2d 0h ago");
  await expect(panel.getByRole("cell", { name: "80 MHz", exact: true })).toHaveCount(2);

  // A full scan is running: neither scan may start (in shadow mode neither may anyway).
  await expect(panel.getByRole("button", { name: "Quick scan" })).toBeDisabled();
  await expect(panel.getByRole("button", { name: "Full scan running…" })).toBeDisabled();
});

test("the scan grid follows a full scan without an event, and a stuck AP holds no buttons", async ({ page }) => {
  const now = Math.floor(Date.now() / 1000);
  let state = "scanning";
  const ap = (mac: string, name: string, full_scan: object | null, full_scan_refusal: string | null) => ({
    mac,
    name,
    channel: 36,
    bw: 80,
    scanned_at: now - 120,
    scanning: false,
    cells: [{ channel: 36, width: 80, utilization: 10, interference: -95, ts: now - 120 }],
    full_scan,
    full_scan_refusal,
  });
  await page.route("**/api/rf/spectrum?*", (route) =>
    route.fulfill({
      json: {
        band: "na",
        country: null,
        channels: [36, 40, 44, 48].map((channel) => ({ channel, allowed: true, dfs: false })),
        aps: [
          ap("02:00:00:00:00:01", "Hall", { asked: now - 900, started: now - 890, results: now - 850, ended: null, state: "stuck" }, "scanning already"),
          // Running, then (no event: its AP went offline) interrupted.
          ap("02:00:00:00:00:02", "Attic", { asked: now - 20, started: now - 10, results: null, ended: state === "scanning" ? null : now, state }, state === "scanning" ? "scanning already" : "offline"),
        ],
      },
    }),
  );
  await page.goto("/radios");
  await page.getByRole("button", { name: "Environment", exact: true }).click();
  const panel = page.locator(".panel").filter({ hasText: "Channel scan" });
  await expect(panel.getByRole("rowheader", { name: /Attic/ })).toContainText("scanning all widths…");
  await expect(panel.getByRole("button", { name: "Full scan running…" })).toBeVisible();
  state = "interrupted";
  await expect(panel.getByRole("rowheader", { name: /Attic/ })).toContainText("full scan interrupted", { timeout: 10_000 });
  // Only Hall's stuck scan is left: it holds neither button (in shadow mode both are off anyway).
  await expect(panel.getByRole("button", { name: "Full scan", exact: true })).toBeVisible();
  await expect(panel.getByRole("rowheader", { name: /Hall/ })).toContainText("full scan stuck: restart the AP");
});

test("the note that a full scan started goes once the scans are over", async ({ page }) => {
  const now = Math.floor(Date.now() / 1000);
  let full_scan: object | null = null;
  // Active mode, so the buttons are offered.
  await page.route("**/api/status", async (route) => {
    const res = await route.fetch();
    await route.fulfill({ response: res, json: { ...(await res.json()), mode: "active" } });
  });
  await page.route("**/api/rf/full-scan", (route) => {
    full_scan = { asked: now, sent: null, started: null, results: null, ended: null, state: "asked" };
    return route.fulfill({ json: { scanning: ["02:00:00:00:00:01"], refused: [] } });
  });
  await page.route("**/api/rf/spectrum?*", (route) =>
    route.fulfill({
      json: {
        band: "na",
        country: null,
        channels: [36, 40, 44, 48].map((channel) => ({ channel, allowed: true, dfs: false })),
        aps: [
          {
            mac: "02:00:00:00:00:01",
            name: "Hall",
            channel: 36,
            bw: 80,
            scanned_at: now - 120,
            scanning: false,
            cells: [{ channel: 36, width: 80, utilization: 10, interference: -95, ts: now - 120 }],
            full_scan,
            full_scan_refusal: full_scan && (full_scan as { state: string }).state === "asked" ? "scanning already" : null,
          },
        ],
      },
    }),
  );
  await page.goto("/radios");
  await page.getByRole("button", { name: "Environment", exact: true }).click();
  const panel = page.locator(".panel").filter({ hasText: "Channel scan" });
  await panel.getByRole("button", { name: "Full scan", exact: true }).click();
  const note = panel.getByText("1 APs scanning all widths; the grid updates when they finish.");
  await expect(note).toBeVisible();
  await expect(panel.getByRole("button", { name: "Full scan running…" })).toBeVisible();
  full_scan = { asked: now, sent: now + 1, started: null, results: now + 45, ended: now + 45, state: "done" };
  await expect(panel.getByRole("button", { name: "Full scan", exact: true })).toBeVisible({ timeout: 10_000 });
  await expect(note).toHaveCount(0);
});
