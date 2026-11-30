import { meta } from "./copy";
import { SITE_URL, REPO_URL } from "./links";
import { faqs } from "./faq";

/** Injected into index.html by scripts/postbuild.mjs so it is not duplicated in the RSC payload. */
export const jsonLd = [
  {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    name: "Sift",
    description: meta.pitch,
    operatingSystem: "macOS 14+",
    applicationCategory: "UtilitiesApplication",
    offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
    license: "https://opensource.org/licenses/MIT",
    codeRepository: REPO_URL,
    url: SITE_URL,
  },
  {
    "@context": "https://schema.org",
    "@type": "FAQPage",
    mainEntity: faqs.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })),
  },
];
