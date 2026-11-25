import Page from "@/components/ui/Page";

export type TechRootIndexProps = {
  title: string;
  heading: string;
  description: string;
};

export default function TechRootIndex({ heading, description }: TechRootIndexProps) {
  return (
    <Page
      title={heading}
      description={description}
      width="narrow"
    />
  );
}
