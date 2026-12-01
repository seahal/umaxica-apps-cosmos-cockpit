import type { router as inertiaRouter } from "@inertiajs/react";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, expect, it, vi } from "vitest";

import ExperienceSettings from "@/features/experience/ExperienceSettings";
import BaseAppSettings from "@/pages/base/app/experience/settings";
import BaseComSettings from "@/pages/base/com/experience/settings";
import BaseOrgSettings from "@/pages/base/org/experience/settings";

const { patch, reset } = vi.hoisted(() => ({
  patch: vi.fn<typeof inertiaRouter.patch>(),
  reset: vi.fn<typeof inertiaRouter.delete>(),
}));

vi.mock("@inertiajs/react", () => ({
  Link: "a",
  router: { patch, delete: reset },
  usePage: () => ({ props: { errors: {} } }),
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

it("submits the edited Experience value to the server's fixed guest path", () => {
  render(
    <ExperienceSettings
      kind="select"
      title="Region"
      form={{
        action: "/guest/experience/region?ri=jp",
        field: "value",
        label: "Region",
        value: "jp",
        choices: [
          { value: "jp", label: "Japan" },
          { value: "us", label: "United States" },
        ],
        submit_label: "Save",
        submitting_label: "Saving…",
      }}
    />,
  );

  fireEvent.change(screen.getByRole("combobox", { name: "Region", hidden: true }), {
    target: { value: "us" },
  });
  fireEvent.click(screen.getByRole("button", { name: "Save" }));

  expect(patch.mock.calls[0]?.slice(0, 2)).toEqual([
    "/guest/experience/region?ri=jp",
    { value: "us" },
  ]);
});

it("records a refusal when all optional cookie categories are left unchecked", () => {
  render(
    <ExperienceSettings
      kind="consent"
      title="Cookie settings"
      consent_form={{
        action: "/browser/consent?ri=jp",
        scope: "cookie",
        necessary_label: "Strictly necessary cookies",
        categories: [
          { key: "functional", label: "Functional cookies", value: false },
          { key: "performant", label: "Performance cookies", value: false },
          { key: "targetable", label: "Targeting cookies", value: false },
        ],
        submit_label: "Save",
        submitting_label: "Saving…",
      }}
    />,
  );

  fireEvent.click(screen.getByRole("button", { name: "Save" }));

  expect(patch.mock.calls[0]?.slice(0, 2)).toEqual([
    "/browser/consent?ri=jp",
    { cookie: { consented: false, functional: false, performant: false, targetable: false } },
  ]);
});

it("requires confirmation before resetting the current unit", () => {
  render(
    <ExperienceSettings
      kind="index"
      title="Remembered choices"
      reset={{
        action: "/browser/affinity?ri=jp",
        label: "Reset settings",
        confirmation_label: "I want to reset these settings.",
        submitting_label: "Resetting…",
      }}
    />,
  );

  const button = screen.getByRole<HTMLButtonElement>("button", { name: "Reset settings" });
  expect(button.disabled).toBe(true);
  expect(reset).not.toHaveBeenCalled();

  fireEvent.click(screen.getByRole("checkbox", { name: "I want to reset these settings." }));
  expect(button.disabled).toBe(false);
  fireEvent.click(button);

  expect(reset.mock.calls[0]?.[0]).toBe("/browser/affinity?ri=jp");
});

it("shows the persisted notification state and submits the selected opt-out", () => {
  render(
    <ExperienceSettings
      kind="select"
      title="Notifications"
      form={{
        action: "/identity/notification?ri=jp",
        field: "web_push",
        label: "Web push notifications",
        value: "unset",
        choices: [
          { value: "unset", label: "No choice made", disabled: true },
          { value: "enabled", label: "Enabled" },
          { value: "disabled", label: "Disabled" },
        ],
        submit_label: "Save",
        submitting_label: "Saving…",
      }}
    />,
  );

  const field = screen.getByRole<HTMLSelectElement>("combobox", {
    name: "Web push notifications",
    hidden: true,
  });
  expect(field.value).toBe("unset");
  fireEvent.change(field, { target: { value: "disabled" } });
  fireEvent.click(screen.getByRole("button", { name: "Save" }));

  expect(patch.mock.calls[0]?.slice(0, 2)).toEqual([
    "/identity/notification?ri=jp",
    { web_push: "disabled" },
  ]);
});

it.each([BaseAppSettings, BaseComSettings, BaseOrgSettings])(
  "renders the server-declared settings links on each Base surface",
  (Settings) => {
    render(
      <Settings
        kind="index"
        title="Browser settings"
        screens={[
          { label: "Cookie settings", href: "/browser/consent?ri=jp" },
          { label: "Remembered choices", href: "/browser/affinity?ri=jp" },
        ]}
      />,
    );

    expect(screen.getByRole("link", { name: "Cookie settings" }).getAttribute("href")).toBe(
      "/browser/consent?ri=jp",
    );
    expect(screen.getByRole("link", { name: "Remembered choices" }).getAttribute("href")).toBe(
      "/browser/affinity?ri=jp",
    );
  },
);

it("keeps account settings in one panel with named sections and the existing destinations", () => {
  render(
    <ExperienceSettings
      kind="index"
      title="Account experience"
      back_link={{ label: "Identity", href: "/identity?ri=jp" }}
      groups={[
        {
          label: "Region",
          items: [{ label: "Country", href: "/identity/experience/region/edit?ri=jp" }],
        },
        {
          label: "Reset",
          items: [{ label: "Reset account settings", href: "/identity/experience/edit?ri=jp" }],
        },
      ]}
    />,
  );

  const region = screen.getByRole("list", { name: "Region" });
  const resetList = screen.getByRole("list", { name: "Reset" });

  expect(region.parentElement?.parentElement).toBe(resetList.parentElement?.parentElement);
  expect(screen.getByRole("link", { name: "Country" }).getAttribute("href")).toBe(
    "/identity/experience/region/edit?ri=jp",
  );
  expect(screen.getByRole("link", { name: "Reset account settings" }).getAttribute("href")).toBe(
    "/identity/experience/edit?ri=jp",
  );
  expect(screen.queryByRole("button", { name: "Reset account settings" })).toBeNull();
});
