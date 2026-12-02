import type { router as inertiaRouter } from "@inertiajs/react";
import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, assert, expect, it, vi } from "vitest";

import ExperienceSettings from "@/features/experience/ExperienceSettings";
import BaseAppSettings from "@/pages/base/app/experience/settings";
import BaseComSettings from "@/pages/base/com/experience/settings";
import BaseOrgSettings from "@/pages/base/org/experience/settings";

const { patch, reset, pageErrors } = vi.hoisted(() => ({
  pageErrors: {} as Record<string, string>,
  patch: vi.fn<typeof inertiaRouter.patch>(),
  reset: vi.fn<typeof inertiaRouter.delete>(),
}));

vi.mock("@inertiajs/react", () => ({
  Link: "a",
  router: { patch, delete: reset },
  usePage: () => ({ props: { errors: pageErrors } }),
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
  for (const key of Object.keys(pageErrors)) {
    delete pageErrors[key];
  }
});

type VisitCallbacks = { onStart?: () => void; onFinish?: () => void; onSuccess?: () => void };

/** The visit callbacks the form handed the router, run as Inertia would around a request. */
function callbacksOf(options: unknown): Required<VisitCallbacks> {
  const { onStart, onFinish, onSuccess } = (options ?? {}) as VisitCallbacks;
  if (!onStart || !onFinish || !onSuccess) {
    throw new Error("the form did not pass start, finish and success callbacks");
  }
  return { onStart, onFinish, onSuccess };
}

const regionForm = {
  action: "/guest/experience/region?ri=jp",
  field: "value" as const,
  label: "Region",
  value: "jp",
  choices: [
    { value: "jp", label: "Japan" },
    { value: "us", label: "United States" },
  ],
  submit_label: "Save",
  submitting_label: "Saving…",
};

const consentForm = {
  action: "/browser/consent?ri=jp",
  scope: "cookie" as const,
  necessary_label: "Strictly necessary cookies",
  categories: [
    { key: "functional" as const, label: "Functional cookies", value: false },
    { key: "performant" as const, label: "Performance cookies", value: true },
    { key: "targetable" as const, label: "Targeting cookies", value: false },
  ],
  submit_label: "Save",
  submitting_label: "Saving…",
};

const resetCopy = {
  action: "/browser/affinity?ri=jp",
  label: "Reset settings",
  confirmation_label: "I want to reset these settings.",
  submitting_label: "Resetting…",
};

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

it("renders the page description and a full-page back link the server declared", () => {
  render(
    <ExperienceSettings
      kind="index"
      title="Browser settings"
      description="Choices kept in this browser."
      back_link={{ label: "Dashboard", href: "/dashboard?ri=jp", visit: "document" }}
    />,
  );

  expect(screen.getByText("Choices kept in this browser.")).toBeTruthy();
  expect(screen.getByRole("link", { name: /Dashboard/u }).getAttribute("href")).toBe(
    "/dashboard?ri=jp",
  );
});

it("disables the select form while saving and shows its submitting label", () => {
  render(
    <ExperienceSettings
      kind="select"
      title="Region"
      form={regionForm}
    />,
  );

  fireEvent.change(screen.getByRole("combobox", { name: "Region", hidden: true }), {
    target: { value: "us" },
  });
  fireEvent.click(screen.getByRole("button", { name: "Save" }));
  const { onStart, onFinish, onSuccess } = callbacksOf(patch.mock.calls[0]?.[2]);

  act(onStart);
  expect(screen.getByRole<HTMLButtonElement>("button", { name: "Saving…" }).disabled).toBe(true);

  act(onSuccess);
  act(onFinish);
  expect(screen.getByRole<HTMLButtonElement>("button", { name: "Save" }).disabled).toBe(false);
  // After a successful save the field shows the server's value again, not the stale draft.
  expect(
    screen.getByRole<HTMLSelectElement>("combobox", { name: "Region", hidden: true }).value,
  ).toBe("jp");
});

it("shows the server-supplied field error on the select form", () => {
  render(
    <ExperienceSettings
      kind="select"
      title="Region"
      form={{ ...regionForm, error: "Choose a supported region." }}
    />,
  );

  expect(screen.getAllByText("Choose a supported region.").length).toBeGreaterThan(0);
});

it("shows a validation error the Inertia response returned for the field", () => {
  pageErrors["value"] = "That region is not available.";

  render(
    <ExperienceSettings
      kind="select"
      title="Region"
      form={regionForm}
    />,
  );

  expect(screen.getAllByText("That region is not available.").length).toBeGreaterThan(0);
});

it("keeps submit disabled while a disabled placeholder choice is selected", () => {
  render(
    <ExperienceSettings
      kind="select"
      title="Notifications"
      form={{
        ...regionForm,
        value: "unset",
        choices: [
          { value: "unset", label: "No choice made", disabled: true },
          { value: "enabled", label: "Enabled" },
        ],
      }}
    />,
  );

  expect(screen.getByRole<HTMLButtonElement>("button", { name: "Save" }).disabled).toBe(true);
});

it("records consent when one optional category is selected and reports its saving state", () => {
  render(
    <ExperienceSettings
      kind="consent"
      title="Cookie settings"
      consent_form={consentForm}
    />,
  );

  fireEvent.click(screen.getByRole("checkbox", { name: "Functional cookies" }));
  fireEvent.click(screen.getByRole("checkbox", { name: "Performance cookies" }));
  fireEvent.click(screen.getByRole("button", { name: "Save" }));

  expect(patch.mock.calls[0]?.slice(0, 2)).toEqual([
    "/browser/consent?ri=jp",
    { cookie: { consented: true, functional: true, performant: false, targetable: false } },
  ]);

  const { onStart, onFinish, onSuccess } = callbacksOf(patch.mock.calls[0]?.[2]);
  act(onStart);
  expect(screen.getByRole<HTMLButtonElement>("button", { name: "Saving…" }).disabled).toBe(true);
  act(onSuccess);
  act(onFinish);
  // The saved draft is dropped, so the checkboxes show the server's values again.
  expect(
    screen.getByRole<HTMLInputElement>("checkbox", { name: "Performance cookies" }).checked,
  ).toBe(true);
});

it("shows the consent form error the server returned", () => {
  render(
    <ExperienceSettings
      kind="consent"
      title="Cookie settings"
      consent_form={{ ...consentForm, error: "Cookie settings could not be saved." }}
    />,
  );

  expect(screen.getByRole("alert").textContent).toBe("Cookie settings could not be saved.");
});

it("renders a standalone reset screen with its error and does not submit unconfirmed", () => {
  render(
    <ExperienceSettings
      kind="reset"
      title="Reset"
      reset={{ ...resetCopy, error: "Reset failed." }}
    />,
  );

  expect(screen.getByRole("alert").textContent).toBe("Reset failed.");
  const button = screen.getByRole<HTMLButtonElement>("button", { name: "Reset settings" });
  const form = button.closest("form");
  assert(form, "the reset button is not inside a form");

  fireEvent.submit(form);

  expect(reset).not.toHaveBeenCalled();
});

it("reports the reset in progress and clears the confirmation after it succeeds", () => {
  render(
    <ExperienceSettings
      kind="reset"
      title="Reset"
      reset={resetCopy}
    />,
  );

  fireEvent.click(screen.getByRole("checkbox", { name: "I want to reset these settings." }));
  fireEvent.click(screen.getByRole("button", { name: "Reset settings" }));
  const { onStart, onFinish, onSuccess } = callbacksOf(reset.mock.calls[0]?.[1]);

  act(onStart);
  expect(screen.getByRole<HTMLButtonElement>("button", { name: "Resetting…" }).disabled).toBe(true);
  act(onSuccess);
  act(onFinish);

  expect(
    screen.getByRole<HTMLInputElement>("checkbox", { name: "I want to reset these settings." })
      .checked,
  ).toBe(false);
  expect(screen.getByRole<HTMLButtonElement>("button", { name: "Reset settings" }).disabled).toBe(
    true,
  );
});
