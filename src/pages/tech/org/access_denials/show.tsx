import Page from "@/components/ui/Page";

export type TechAccessDenialShowProps = {
  title: string;
  heading: string;
  description: string;
};

export default function TechAccessDenialShow({ heading, description }: TechAccessDenialShowProps) {
  return (
    <Page
      title={heading}
      description={description}
      width="narrow"
    />
  );
}
