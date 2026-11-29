import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";

import EmailsIndex from "@/pages/base/app/identity/emails/index";
import TelephonesIndex from "@/pages/base/app/identity/telephones/index";

const backLink = { label: "Back", href: "/identity" };

describe("identity emails index", () => {
  const shared = {
    title: "Emails",
    description: "Registered email addresses",
    empty_message: "No email addresses.",
    back_link: backLink,
    columns: ["Address", "Status"],
    add_unavailable_message: "Adding an email address is unavailable.",
  };

  it("lists the addresses", () => {
    const html = renderToStaticMarkup(
      <EmailsIndex
        {...shared}
        rows={[
          {
            key: "eml_1",
            href: "/identity/emails/eml_1/edit",
            cells: ["someone@example.com", "Verified"],
          },
        ]}
      />,
    );

    expect(html).toContain('href="/identity/emails/eml_1/edit"');
    expect(html).toContain(">someone@example.com</a>");
    expect(html).toContain("Verified");
    expect(html).not.toContain("No email addresses.");
  });

  it("renders the empty row", () => {
    const html = renderToStaticMarkup(
      <EmailsIndex
        {...shared}
        rows={[]}
      />,
    );

    expect(html).toContain("No email addresses.");
  });
});

describe("identity telephone screens", () => {
  const shared = {
    title: "Telephones",
    description: "Registered phone numbers",
    empty_message: "No telephone numbers.",
    back_link: backLink,
    columns: ["Number", "Status"],
    add_unavailable_message: "Adding a phone number is unavailable.",
  };

  it("lists the telephones", () => {
    const html = renderToStaticMarkup(
      <TelephonesIndex
        {...shared}
        rows={[
          {
            key: "tel_1",
            href: null,
            cells: ["+819012345678", "Verified"],
          },
        ]}
      />,
    );

    expect(html).toContain("+819012345678");
    expect(html).toContain("Verified");
  });

  it("renders the empty telephone row", () => {
    const html = renderToStaticMarkup(
      <TelephonesIndex
        {...shared}
        rows={[]}
      />,
    );

    expect(html).toContain("No telephone numbers.");
  });
});
