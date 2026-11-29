import Button from "@/components/ui/Button";
import ButtonLink from "@/components/ui/ButtonLink";
import Page from "@/components/ui/Page";
import { csrfToken } from "@/lib/csrf";

type StepUpAdmissionForm = {
  action: string;
  scope: string;
  pt: string;
  return_target: string;
  submit_label: string;
};

type StepUpAdmissionLink = { href: string; label: string };

type StepUpUnavailable = { message: string; registrations: StepUpAdmissionLink[] };

export type StepUpAdmissionProps = {
  title: string;
  description: string;
  form: StepUpAdmissionForm | null;
  unavailable?: StepUpUnavailable | null;
  cancel: StepUpAdmissionLink;
};

export default function StepUpAdmission({
  title,
  description,
  form,
  unavailable = null,
  cancel,
}: StepUpAdmissionProps) {
  return (
    <Page
      title={title}
      description={description}
      width="narrow"
    >
      {form === null ? (
        <StepUpUnavailableNotice
          unavailable={unavailable}
          cancel={cancel}
        />
      ) : (
        <StepUpAdmissionFormBody
          form={form}
          cancel={cancel}
        />
      )}
    </Page>
  );
}

function StepUpUnavailableNotice({
  unavailable,
  cancel,
}: {
  unavailable: StepUpUnavailable | null;
  cancel: StepUpAdmissionLink;
}) {
  if (unavailable === null) {
    throw new Error("Step-up page without a form must state why no method is available");
  }

  return (
    <div className="flex flex-col gap-4">
      <output>{unavailable.message}</output>
      <div className="flex flex-wrap items-center gap-3">
        {unavailable.registrations.map((registration) => (
          <ButtonLink
            key={registration.href}
            href={registration.href}
          >
            {registration.label}
          </ButtonLink>
        ))}
        <ButtonLink
          href={cancel.href}
          variant="secondary"
        >
          {cancel.label}
        </ButtonLink>
      </div>
    </div>
  );
}

function StepUpAdmissionFormBody({
  form,
  cancel,
}: {
  form: StepUpAdmissionForm;
  cancel: StepUpAdmissionLink;
}) {
  return (
    <form
      action={form.action}
      method="post"
      data-turbo="false"
      className="flex flex-col gap-4"
      onSubmit={(event) => {
        const field = event.currentTarget.elements.namedItem("authenticity_token");
        if (field instanceof HTMLInputElement) {
          field.value = csrfToken();
        }
      }}
    >
      <input
        type="hidden"
        name="authenticity_token"
        defaultValue=""
      />
      <input
        type="hidden"
        name="scope"
        value={form.scope}
        readOnly
      />
      <input
        type="hidden"
        name="pt"
        value={form.pt}
        readOnly
      />
      <input
        type="hidden"
        name="return_target"
        value={form.return_target}
        readOnly
      />
      <div className="flex flex-wrap items-center gap-3">
        <Button type="submit">{form.submit_label}</Button>
        <ButtonLink
          href={cancel.href}
          variant="secondary"
        >
          {cancel.label}
        </ButtonLink>
      </div>
    </form>
  );
}
