import type { router as inertiaRouter } from "@inertiajs/react";
import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, assert, expect, it, vi } from "vitest";

import AppPendingSignIn from "@/pages/base/app/sign/in/pending";
import OrgPendingSignIn from "@/pages/base/org/sign/in/pending";

const { visit } = vi.hoisted(() => ({
  visit: vi.fn<typeof inertiaRouter.visit>(),
}));

vi.mock("@inertiajs/react", () => ({
  Link: "a",
  router: { visit },
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

const reviewCopy = {
  title: "Review display settings",
  description: "Choose which display settings to use for your account.",
  action: "/sign/in/review",
  revision: 2,
  submit_label: "Continue",
  submitting_label: "Working…",
  cancel: { action: "/sign/in/completion", label: "Cancel sign-in" },
  account_label: "Account choice",
  browser_label: "Browser choice",
  keep_label: "Keep account choice",
  adopt_label: "Use browser choice",
  skip_label: "Skip review",
};

it("stages only the selected keep or adopt decisions at the reviewed revision", () => {
  render(
    <AppPendingSignIn
      kind="review"
      {...reviewCopy}
      items={[
        { field: "theme", label: "Theme", account_value: "System default", browser_value: "Dark" },
        {
          field: "language",
          label: "Language",
          account_value: "English",
          browser_value: "Japanese",
        },
      ]}
    />,
  );

  fireEvent.click(
    within(screen.getByRole("radiogroup", { name: "Theme" })).getByRole("radio", {
      name: /Use browser choice/u,
    }),
  );
  fireEvent.click(screen.getByRole("button", { name: "Continue" }));

  expect(visit).toHaveBeenCalledExactlyOnceWith(
    "/sign/in/review",
    expect.objectContaining({
      method: "patch",
      data: { revision: 2, decisions: { theme: "adopt", language: "keep" } },
    }),
  );
});

it("skipping review sends no individual decisions after a browser value was selected", () => {
  render(
    <OrgPendingSignIn
      kind="review"
      {...reviewCopy}
      items={[
        { field: "theme", label: "Theme", account_value: "System default", browser_value: "Dark" },
      ]}
    />,
  );

  fireEvent.click(screen.getByRole("radio", { name: /Use browser choice/u }));
  fireEvent.click(screen.getByRole("button", { name: "Skip review" }));

  expect(visit).toHaveBeenCalledExactlyOnceWith(
    "/sign/in/review",
    expect.objectContaining({ method: "patch", data: { revision: 2, skip: true } }),
  );
});

it("stages the exact eligible selection with the keyboard before confirmation", async () => {
  const user = userEvent.setup();
  render(
    <AppPendingSignIn
      kind="selection"
      title="Select an avatar"
      description="Choose what to use when you sign in."
      action="/sign/in/selection"
      revision={3}
      submit_label="Continue"
      submitting_label="Working…"
      cancel={{ action: "/sign/in/completion", label: "Cancel sign-in" }}
      candidates={[
        {
          key: "primary",
          fields: {
            persona_public_id: "persona-primary",
            organization_public_id: "organization-primary",
            organization_unit_public_id: "unit-primary",
            avatar_public_id: "avatar-primary",
          },
          details: [{ label: "Avatar", value: "Primary avatar" }],
        },
        {
          key: "team",
          fields: {
            persona_public_id: "persona-team",
            organization_public_id: "organization-team",
            organization_unit_public_id: "unit-team",
            avatar_public_id: "avatar-team",
          },
          details: [{ label: "Avatar", value: "Team avatar" }],
        },
      ]}
      empty_message="No eligible choices are available yet."
      selection_label="Available choices"
    />,
  );

  const continueButton = screen.getByRole<HTMLButtonElement>("button", { name: "Continue" });
  expect(continueButton.disabled).toBe(true);
  expect(visit).not.toHaveBeenCalled();

  await user.tab();
  expect(document.activeElement).toBe(screen.getByRole("radio", { name: "Avatar Primary avatar" }));
  await user.keyboard("{ArrowDown}");
  expect(screen.getByRole<HTMLInputElement>("radio", { name: "Avatar Team avatar" }).checked).toBe(
    true,
  );
  await user.tab();
  expect(document.activeElement).toBe(continueButton);
  await user.keyboard("{Enter}");

  expect(visit).toHaveBeenCalledExactlyOnceWith(
    "/sign/in/selection",
    expect.objectContaining({
      method: "patch",
      data: {
        revision: 3,
        persona_public_id: "persona-team",
        organization_public_id: "organization-team",
        organization_unit_public_id: "unit-team",
        avatar_public_id: "avatar-team",
      },
    }),
  );
});

it("runs initial persona setup only after an explicit bootstrap submission", () => {
  render(
    <AppPendingSignIn
      kind="selection"
      title="Select an avatar"
      description="Choose what to use when you sign in."
      action="/sign/in/selection"
      revision={3}
      submit_label="Continue"
      submitting_label="Working…"
      cancel={{ action: "/sign/in/completion", label: "Cancel sign-in" }}
      candidates={[]}
      empty_message="No eligible choices are available yet."
      selection_label="Available choices"
      bootstrap={{ action: "/sign/in/bootstrap", label: "Create your first persona" }}
    />,
  );

  expect(screen.getByText("No eligible choices are available yet.")).toBeTruthy();
  expect(visit).not.toHaveBeenCalled();

  fireEvent.click(screen.getByRole("button", { name: "Create your first persona" }));

  expect(visit).toHaveBeenCalledExactlyOnceWith(
    "/sign/in/bootstrap",
    expect.objectContaining({ method: "post", data: { revision: 3 } }),
  );
});

it("confirms an Org selection by posting only the latest revision", () => {
  render(
    <OrgPendingSignIn
      kind="confirmation"
      title="Confirm sign-in"
      description="Confirm this selection to finish signing in."
      action="/sign/in/completion"
      revision={4}
      submit_label="Finish signing in"
      submitting_label="Working…"
      cancel={{ action: "/sign/in/completion", label: "Cancel sign-in" }}
      details={[
        { label: "Organization", value: "Editorial team" },
        { label: "Unit", value: "Digital" },
      ]}
    />,
  );

  expect(screen.getByText("Editorial team")).toBeTruthy();
  fireEvent.click(screen.getByRole("button", { name: "Finish signing in" }));

  expect(visit).toHaveBeenCalledExactlyOnceWith(
    "/sign/in/completion",
    expect.objectContaining({ method: "post", data: { revision: 4 } }),
  );
});

it("shows the current refusal and cancels through the pending completion action", () => {
  render(
    <OrgPendingSignIn
      kind="selection"
      title="Select an organization"
      description="Choose what to use when you sign in."
      action="/sign/in/selection"
      revision={4}
      submit_label="Continue"
      submitting_label="Working…"
      cancel={{ action: "/sign/in/completion", label: "Cancel sign-in" }}
      candidates={[]}
      empty_message="No eligible choices are available yet."
      selection_label="Available choices"
      error="That choice is no longer available. Select again."
    />,
  );

  expect(screen.getByRole("alert").textContent).toContain("That choice is no longer available.");
  expect(screen.queryByRole("button", { name: "Create your first persona" })).toBeNull();
  fireEvent.click(screen.getByRole("button", { name: "Cancel sign-in" }));

  expect(visit).toHaveBeenCalledExactlyOnceWith(
    "/sign/in/completion",
    expect.objectContaining({ method: "delete", data: { revision: 4 } }),
  );
});

it("ignores a second submission while the first request is in flight", () => {
  render(
    <AppPendingSignIn
      kind="review"
      {...reviewCopy}
      items={[
        { field: "theme", label: "Theme", account_value: "System default", browser_value: "Dark" },
      ]}
    />,
  );

  fireEvent.click(screen.getByRole("button", { name: "Continue" }));
  const onStart = visit.mock.calls[0]?.[1]?.onStart;
  const onFinish = visit.mock.calls[0]?.[1]?.onFinish;
  assert(onStart, "the review form did not pass a start callback");
  assert(onFinish, "the review form did not pass a finish callback");

  // The form's callbacks ignore the visit argument, so they are invoked without one.
  act(() => {
    Reflect.apply(onStart, undefined, []);
  });
  const busyButton = screen.getByRole<HTMLButtonElement>("button", { name: "Working…" });
  const form = busyButton.closest("form");
  assert(form, "the review button is not inside a form");
  fireEvent.submit(form);

  expect(visit).toHaveBeenCalledTimes(1);

  act(() => {
    Reflect.apply(onFinish, undefined, []);
  });
  expect(screen.getByRole("button", { name: "Continue" })).toBeTruthy();
});
