import { router } from "@inertiajs/react";
import { useState, type SubmitEvent } from "react";

import Button from "@/components/ui/Button";
import Card from "@/components/ui/Card";
import ErrorList from "@/components/ui/ErrorList";
import Page from "@/components/ui/Page";
import ExperienceReview, {
  type ExperienceReviewProps,
} from "@/features/sign_in_completion/ExperienceReview";
import InitialSelection, {
  type InitialSelectionProps,
} from "@/features/sign_in_completion/InitialSelection";
import SelectionDetails, {
  type SelectionDetail,
} from "@/features/sign_in_completion/SelectionDetails";

type PendingStep = {
  title: string;
  description: string;
  action: string;
  revision: number;
  submit_label: string;
  submitting_label: string;
  error?: string | null;
  cancel: { action: string; label: string };
};

type PendingSignInProps = PendingStep &
  (
    | ({ kind: "review" } & ExperienceReviewProps)
    | ({ kind: "selection" } & InitialSelectionProps)
    | { kind: "confirmation"; details: SelectionDetail[] }
  );

type RequestData = Record<string, string | boolean | Record<string, string>>;

export default function PendingSignIn(props: PendingSignInProps) {
  const [busy, setBusy] = useState(false);
  const { revision, action, cancel } = props;
  const submitLabel = busy ? props.submitting_label : props.submit_label;

  const visit = (method: "patch" | "post" | "delete", target: string, data: RequestData = {}) => {
    if (busy) {
      return;
    }

    router.visit(target, {
      method,
      data: { ...data, revision },
      onStart: () => setBusy(true),
      onFinish: () => setBusy(false),
    });
  };

  const confirm = (event: SubmitEvent<HTMLFormElement>) => {
    event.preventDefault();
    visit("post", action);
  };

  return (
    <Page
      title={props.title}
      description={props.description}
    >
      <ErrorList
        errors={props.error ? [props.error] : []}
        announce
      />

      {props.kind === "review" ? (
        <ExperienceReview
          key={revision}
          items={props.items}
          account_label={props.account_label}
          browser_label={props.browser_label}
          keep_label={props.keep_label}
          adopt_label={props.adopt_label}
          skip_label={props.skip_label}
          busy={busy}
          submitLabel={submitLabel}
          onReview={(decisions) => visit("patch", action, { decisions })}
          onSkip={() => visit("patch", action, { skip: true })}
        />
      ) : null}

      {props.kind === "selection" ? (
        <InitialSelection
          key={revision}
          candidates={props.candidates}
          empty_message={props.empty_message}
          selection_label={props.selection_label}
          bootstrap={props.bootstrap ?? null}
          busy={busy}
          submitLabel={submitLabel}
          onSelection={(choice) => visit("patch", action, choice)}
          onBootstrap={(bootstrapAction) => visit("post", bootstrapAction)}
        />
      ) : null}

      {props.kind === "confirmation" ? (
        <form
          className="flex flex-col items-start gap-4"
          onSubmit={confirm}
        >
          <Card className="w-full">
            <SelectionDetails details={props.details} />
          </Card>
          <Button
            type="submit"
            isDisabled={busy}
          >
            {submitLabel}
          </Button>
        </form>
      ) : null}

      <div className="border-t border-line pt-4">
        <Button
          type="button"
          variant="secondary"
          isDisabled={busy}
          onPress={() => visit("delete", cancel.action)}
        >
          {cancel.label}
        </Button>
      </div>
    </Page>
  );
}
