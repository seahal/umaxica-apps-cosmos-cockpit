import { useEffect, useState } from "react";

import { useConfirm } from "@/components/ConfirmDialog";
import Button from "@/components/ui/Button";
import { groupedListClass } from "@/components/ui/NavList";
import Page, { type PageUpLink } from "@/components/ui/Page";
import { csrfToken } from "@/lib/csrf";

type SessionRow = {
  current: boolean;
  created: string;
  expires: string;
  sign_out_url: string | null;
};

type Inventory = {
  sessions: SessionRow[];
  sign_out_all_url: string | null;
};

function isActionUrl(value: unknown): value is string {
  return (
    typeof value === "string" &&
    value.startsWith("/") &&
    new URL(value, window.location.origin).origin === window.location.origin
  );
}

function isSessionRow(value: unknown): value is SessionRow {
  return (
    typeof value === "object" &&
    value !== null &&
    "current" in value &&
    typeof value.current === "boolean" &&
    "created" in value &&
    typeof value.created === "string" &&
    "expires" in value &&
    typeof value.expires === "string" &&
    "sign_out_url" in value &&
    (value.current ? value.sign_out_url === null : isActionUrl(value.sign_out_url))
  );
}

function isInventory(value: unknown): value is Inventory {
  return (
    typeof value === "object" &&
    value !== null &&
    "sessions" in value &&
    Array.isArray(value.sessions) &&
    value.sessions.every(isSessionRow) &&
    "sign_out_all_url" in value &&
    (value.sign_out_all_url === null || isActionUrl(value.sign_out_all_url))
  );
}

type Props = {
  title: string;
  description: string;
  inventory_url: string;
  loading_message: string;
  unavailable_message: string;
  empty_message: string;
  current_label: string;
  created_label: string;
  expires_label: string;
  sign_out_label: string;
  sign_out_all_label: string;
  sign_out_confirmation: string;
  sign_out_all_confirmation: string;
  cancel_label: string;
  up_link: PageUpLink;
};

type InventoryState =
  | { status: "loading" | "unavailable" }
  | { status: "ready"; inventory: Inventory };

export default function IdentitySessionsIndex(props: Props) {
  return (
    <Page
      title={props.title}
      description={props.description}
      up={props.up_link}
      upVisit="inertia"
    >
      <SessionInventory
        key={props.inventory_url}
        {...props}
      />
    </Page>
  );
}

function SessionInventory(props: Props) {
  const [state, setState] = useState<InventoryState>({ status: "loading" });

  useEffect(() => {
    const controller = new AbortController();

    // A standalone fetch keeps action URLs out of the Inertia page object and history.
    async function load() {
      try {
        const response = await fetch(props.inventory_url, {
          headers: { Accept: "application/json" },
          mode: "same-origin",
          credentials: "same-origin",
          cache: "no-store",
          redirect: "error",
          signal: controller.signal,
        });
        if (!response.ok) {
          throw new Error("Session inventory request failed");
        }
        const inventory: unknown = await response.json();
        if (!isInventory(inventory)) {
          throw new Error("Invalid session inventory");
        }
        if (!controller.signal.aborted) {
          setState({ status: "ready", inventory });
        }
      } catch {
        if (!controller.signal.aborted) {
          setState({ status: "unavailable" });
        }
      }
    }

    void load();
    return () => controller.abort();
  }, [props.inventory_url]);

  if (state.status !== "ready") {
    return (
      <output>
        {state.status === "loading" ? props.loading_message : props.unavailable_message}
      </output>
    );
  }

  const { sessions, sign_out_all_url: signOutAllUrl } = state.inventory;

  if (sessions.length === 0) {
    return <p>{props.empty_message}</p>;
  }

  return (
    <>
      <ul className={groupedListClass}>
        {sessions.map((session) => (
          <li
            key={session.sign_out_url ?? "current"}
            className="flex flex-col items-start gap-3 p-4"
          >
            {session.current && <strong>{props.current_label}</strong>}
            <dl className="grid grid-cols-2 gap-x-4 gap-y-1">
              <dt>{props.created_label}</dt>
              <dd>{session.created}</dd>
              <dt>{props.expires_label}</dt>
              <dd>{session.expires}</dd>
            </dl>
            {session.sign_out_url && (
              <SignOutForm
                action={session.sign_out_url}
                label={props.sign_out_label}
                message={props.sign_out_confirmation}
                cancelLabel={props.cancel_label}
              />
            )}
          </li>
        ))}
      </ul>
      {signOutAllUrl && (
        <SignOutForm
          action={signOutAllUrl}
          label={props.sign_out_all_label}
          message={props.sign_out_all_confirmation}
          cancelLabel={props.cancel_label}
        />
      )}
    </>
  );
}

function SignOutForm({
  action,
  label,
  message,
  cancelLabel,
}: {
  action: string;
  label: string;
  message: string;
  cancelLabel: string;
}) {
  const { confirm, dialog } = useConfirm();
  // A document submission lets Rails redirect to Step-Up without replaying the mutation.
  return (
    <form
      action={action}
      method="post"
      data-turbo="false"
      onSubmit={(event) => {
        event.preventDefault();
        const form = event.currentTarget;
        confirm({ message, confirmLabel: label, cancelLabel }, () => form.submit());
      }}
    >
      <input
        type="hidden"
        name="_method"
        value="delete"
      />
      <input
        type="hidden"
        name="authenticity_token"
        value={csrfToken()}
      />
      <Button
        type="submit"
        variant="danger"
      >
        {label}
      </Button>
      {dialog}
    </form>
  );
}
