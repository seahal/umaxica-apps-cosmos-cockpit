import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, it, vi } from "vitest";

import CredentialDetail from "@/features/base_identity/CredentialDetail";

vi.mock("@inertiajs/react", () => ({ Link: "a" }));

afterEach(cleanup);

const backLink = { label: "Identity", href: "/identity?ri=jp" };
const fields = [{ term: "Reference", description: "cred_1" }];

it("shows the description, notice, edit link and extra content the server supplied", () => {
  render(
    <CredentialDetail
      title="Credential"
      back_link={backLink}
      fields={fields}
      description="A credential on this account."
      notice="This credential cannot be removed."
      edit_link={{ label: "Rename", href: "/identity/credentials/cred_1/edit?ri=jp" }}
    >
      <p>Extra detail</p>
    </CredentialDetail>,
  );

  expect(screen.getByText("A credential on this account.")).toBeTruthy();
  expect(screen.getByText("This credential cannot be removed.")).toBeTruthy();
  expect(screen.getByRole("link", { name: "Rename" }).getAttribute("href")).toBe(
    "/identity/credentials/cred_1/edit?ri=jp",
  );
  expect(screen.getByText("Extra detail")).toBeTruthy();
  expect(screen.getByText("cred_1")).toBeTruthy();
});

it("omits the optional description, notice and edit link when absent", () => {
  render(
    <CredentialDetail
      title="Credential"
      back_link={backLink}
      fields={fields}
    />,
  );

  expect(screen.getByText("cred_1")).toBeTruthy();
  expect(screen.queryByRole("link", { name: "Rename" })).toBeNull();
  expect(screen.queryByText("This credential cannot be removed.")).toBeNull();
});
