# HeyTanda

Private, interest-free tandas (rotating savings groups) between people who know each other, paid with CoDi through the Pey API. Built for Hackatón México 2026.

**Status:** work in progress. The rules of the tanda, the CoDi charges, CLABE registration and phone verification are written and tested locally. The app covers sign up, networks, tandas and payments. Real CoDi charges wait for Pey's written authorization.

## How it works

- **Invitation only.** You join a network with a link from someone in it. There is no public directory.
- **The app never holds money.** Each payment goes by CoDi from one member's account to another member's account.
- **Two halves.** Every round pays two members, and everyone collects twice: once early, once late. In a tanda of 10 nobody can owe more than 4 quotas (9 in a classic tanda), and the last pair never owes anything.
- **Late members do not collect** until they catch up.
- **Limits grow with your record.** Quotas start at $200 and one tanda at a time. The best records collect first; newcomers go last.
- **If someone leaves owing,** they lose their second half, the remaining gap is split evenly among the group, and the debt stays visible in their networks until it is paid.

This lowers the risk of a tanda; it does not remove it.

## Run

```bash
npm install
npm run dev      # http://localhost:5174
npm run build    # type check + Vite; what Vercel runs
```

## Structure

```
src/                   Vue 3 app (Vite, TypeScript, Pinia, Tailwind 4 + daisyUI 5)
supabase/migrations/   schema, rules (schedule, holds, settlement, rating), access (RLS)
supabase/functions/    Edge Functions: charges, Pey webhook, CLABE, phone codes
supabase/tests/        pgTAP tests; helpers.psql is included by each one
```

## Tests

```bash
npx supabase@latest start -x postgrest,studio,edge-runtime,imgproxy,logflare,vector,supavisor,realtime,storage-api,mailpit,postgres-meta
npx supabase@latest test db
```

Local ports are 5532x, so it can run next to another Supabase project.

## Prior components

The Supabase configuration was adapted from [Cartoncitos](https://github.com/En8oy/cartoncitos-hackaton), by the same author and built during the same hackathon.
