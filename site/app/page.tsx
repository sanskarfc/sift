import { Hero } from "@/components/sections/Hero";
import { Sort, Sure, Auto, Search, Ask } from "@/components/sections/Demos";
import { Clean } from "@/components/sections/Clean";
import { AppShots } from "@/components/sections/AppShots";
import { Agents } from "@/components/sections/Agents";
import { Private } from "@/components/sections/Private";
import { Compare } from "@/components/sections/Compare";
import { Free } from "@/components/sections/Free";
import { Faq } from "@/components/sections/Faq";
import { Nav, Footer } from "@/components/sections/Chrome";
import { getStars, getVersion } from "@/lib/github";

export default async function Page() {
  const [stars, version] = await Promise.all([getStars(), getVersion()]);
  return (
    <>
      <Nav stars={stars} />
      <main id="main" tabIndex={-1}>
        <Hero stars={stars} />
        <Sort />
        <Sure />
        <Auto />
        <Search />
        <Ask />
        <Clean />
        <AppShots />
        <Agents />
        <Private />
        <Compare />
        <Free stars={stars} version={version} />
        <Faq />
      </main>
      <Footer />
    </>
  );
}
