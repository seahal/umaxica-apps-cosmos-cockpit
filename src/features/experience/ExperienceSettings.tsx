import { router, usePage } from "@inertiajs/react";
import { useState, type SubmitEvent } from "react";

import Button from "@/components/ui/Button";
import Checkbox from "@/components/ui/Checkbox";
import NavList, { GroupedNavList, type NavListItem } from "@/components/ui/NavList";
import Page, { type PageUpLink, type PageUpVisit } from "@/components/ui/Page";
import Select from "@/components/ui/Select";

type PageCopy = {
  title: string;
  description?: string;
  back_link?: (PageUpLink & { visit?: PageUpVisit }) | null;
};

type Submission = {
  action: string;
  submit_label: string;
  submitting_label: string;
  error?: string;
};

type SelectForm = Submission & {
  field: "value" | "web_push";
  label: string;
  value: string;
  choices: { value: string; label: string; disabled?: boolean }[];
};

type ConsentForm = Submission & {
  scope: "cookie";
  necessary_label: string;
  categories: { key: "functional" | "performant" | "targetable"; label: string; value: boolean }[];
};

type Reset = {
  action: string;
  label: string;
  confirmation_label: string;
  submitting_label: string;
  error?: string;
};

type SettingsGroup = { label: string; items: NavListItem[] };

type SettingsProps = PageCopy &
  (
    | { kind: "index"; screens?: NavListItem[]; groups?: SettingsGroup[]; reset?: Reset }
    | { kind: "reset"; reset: Reset }
    | { kind: "select"; form: SelectForm }
    | { kind: "consent"; consent_form: ConsentForm }
  );

export default function ExperienceSettings(props: SettingsProps) {
  const { title, description, back_link: backLink } = props;

  return (
    <Page
      title={title}
      {...(description === undefined ? {} : { description })}
      up={backLink ?? null}
      upVisit={backLink?.visit ?? "inertia"}
    >
      {props.kind === "index" ? (
        <>
          {props.groups?.length ? (
            <GroupedNavList
              groups={props.groups}
              visit="inertia"
            />
          ) : null}
          {props.screens?.length ? (
            <NavList
              items={props.screens}
              visit="inertia"
            />
          ) : null}
          {props.reset ? (
            <ResetSettingsForm
              key={props.reset.action}
              reset={props.reset}
            />
          ) : null}
        </>
      ) : null}
      {props.kind === "reset" ? <ResetSettingsForm reset={props.reset} /> : null}
      {props.kind === "select" ? (
        <SelectSettingsForm
          key={props.form.action}
          form={props.form}
        />
      ) : null}
      {props.kind === "consent" ? (
        <ConsentSettingsForm
          key={props.consent_form.action}
          form={props.consent_form}
        />
      ) : null}
    </Page>
  );
}

function SelectSettingsForm({ form }: { form: SelectForm }) {
  const [draft, setDraft] = useState<string>();
  const [processing, setProcessing] = useState(false);
  const { errors } = usePage().props;
  const error = form.error ?? errors[form.field];
  const value = draft ?? form.value;

  const submit = (event: SubmitEvent<HTMLFormElement>) => {
    event.preventDefault();

    router.patch(
      form.action,
      { [form.field]: value },
      {
        onStart: () => setProcessing(true),
        onFinish: () => setProcessing(false),
        onSuccess: () => setDraft((current) => (current === draft ? undefined : current)),
      },
    );
  };

  return (
    <form
      onSubmit={submit}
      className="flex flex-col items-start gap-4"
    >
      <Select
        label={form.label}
        name={form.field}
        value={value}
        isDisabled={processing}
        onChange={setDraft}
        {...(error === undefined ? {} : { errorMessage: error })}
        options={form.choices.map(({ value: optionValue, label, disabled }) => ({
          value: optionValue,
          label,
          isDisabled: disabled === true,
        }))}
      />
      <Button
        type="submit"
        isDisabled={
          processing || form.choices.some((choice) => choice.value === value && choice.disabled)
        }
      >
        {processing ? form.submitting_label : form.submit_label}
      </Button>
    </form>
  );
}

function ConsentSettingsForm({ form }: { form: ConsentForm }) {
  const [draft, setDraft] = useState<
    Partial<Record<ConsentForm["categories"][number]["key"], boolean>>
  >({});
  const [processing, setProcessing] = useState(false);

  const submit = (event: SubmitEvent<HTMLFormElement>) => {
    event.preventDefault();
    const categories = Object.fromEntries(
      form.categories.map(({ key, value }) => [key, draft[key] ?? value]),
    );

    router.patch(
      form.action,
      {
        [form.scope]: {
          consented: Object.values(categories).some(Boolean),
          ...categories,
        },
      },
      {
        onStart: () => setProcessing(true),
        onFinish: () => setProcessing(false),
        onSuccess: () => setDraft((current) => (current === draft ? {} : current)),
      },
    );
  };

  return (
    <form
      onSubmit={submit}
      className="flex flex-col items-start gap-4"
    >
      {form.error ? (
        <p
          role="alert"
          className="text-base text-error"
        >
          {form.error}
        </p>
      ) : null}
      <fieldset className="flex flex-col gap-2">
        <Checkbox
          isSelected
          isDisabled
        >
          {form.necessary_label}
        </Checkbox>
        {form.categories.map(({ key, label, value }) => (
          <Checkbox
            key={key}
            name={`${form.scope}[${key}]`}
            isSelected={draft[key] ?? value}
            onChange={(selected) => setDraft((current) => ({ ...current, [key]: selected }))}
          >
            {label}
          </Checkbox>
        ))}
      </fieldset>
      <Button
        type="submit"
        isDisabled={processing}
      >
        {processing ? form.submitting_label : form.submit_label}
      </Button>
    </form>
  );
}

function ResetSettingsForm({ reset }: { reset: Reset }) {
  const [confirmed, setConfirmed] = useState(false);
  const [processing, setProcessing] = useState(false);

  const submit = (event: SubmitEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!confirmed) {
      return;
    }

    router.delete(reset.action, {
      onStart: () => setProcessing(true),
      onFinish: () => setProcessing(false),
      onSuccess: () => setConfirmed(false),
    });
  };

  return (
    <form
      onSubmit={submit}
      className="flex flex-col items-start gap-4 border-t border-line pt-6"
    >
      {reset.error ? (
        <p
          role="alert"
          className="text-base text-error"
        >
          {reset.error}
        </p>
      ) : null}
      <Checkbox
        isSelected={confirmed}
        onChange={setConfirmed}
      >
        {reset.confirmation_label}
      </Checkbox>
      <Button
        type="submit"
        variant="danger"
        isDisabled={!confirmed || processing}
      >
        {processing ? reset.submitting_label : reset.label}
      </Button>
    </form>
  );
}
