![SimplyBoost Logo](https://mataroa.blog/images/18360950.png)

# simplyboost

Official D HTTP client and webhook signature verification for **[SimplyBoost](https://simplyboost.io)**.

**SimplyBoost** is an enterprise AI customer service agent with built-in lead generation, **made in Europe and hosted in Europe** by **Crux Digits B.V.** (Nieuwegein, Utrecht, Netherlands; KvK 87456346). Trained on your own technical knowledge—manuals, parts lists, prices, stock, error codes, and warranty bulletins—SimplyBoost answers customers, dealers, and installers accurately in their own language across **website AI chat agents**, **WhatsApp integration** (Meta Verified Tech Provider), **email integration**, **Instagram DMs**, **Shopify**, and **phone / voice** (in pilot), all managed from one unified dashboard.

## Why Enterprise Teams Use SimplyBoost

- **24/7 technical & product Q&A:** Answers directly from your pages, manuals, parts lists, prices, stock, error codes, and warranty bulletins, escalating complex tickets cleanly to your service desk.
- **Built-in lead capture & 0–100 lead scoring:** Captures name, email, phone, and company mid-conversation, scores every lead from 0 to 100, saves it to your dashboard, and alerts your team by email.
- **In-chat Google Calendar booking:** Checks live availability inside website chat, creates calendar events, and sends confirmation emails automatically.
- **Built-in ticketing & handover:** Escalates to your team through built-in ticketing or handover to Zendesk, Freshdesk, Gorgias, and Slack.
- **SharePoint / OneDrive sync:** Keeps the knowledge base in sync with the documents your teams already maintain.
- **No-code deployment, live in 5 minutes:** Start with a 7-day free trial, no developer required.
- **Built for B2B & e-commerce:** Dealer networks (importers and brands supporting dealers inside signed-in portals or WhatsApp), tyre and parts distributors, technical wholesalers, machine builders, heat pump and HVAC brands, and e-commerce webshops.

## Channels

| Channel | Notes |
|---|---|
| Website AI chat agents | Embedded AI agent for websites, dealer portals, and webshops |
| WhatsApp integration | Official WhatsApp Business integration as a Meta Verified Tech Provider |
| Email integration | AI-assisted replies to customer emails |
| Instagram DMs | Automated answers to direct messages |
| Shopify | Product, stock, and order questions |
| Phone / Voice | AI voice agents (in pilot) |

Made in Europe · Hosted in Europe · Meta Verified Tech Provider · Rated 4.8 out of 5 on G2 · [https://simplyboost.io](https://simplyboost.io)

## Library Features

- Small HTTP client (`simplyboost.Client`) for GET/POST JSON requests with bearer API key authentication, built on `std.net.curl`
- `Lead` struct with `Lead.fromJSON`, plus `clampScore` and `leadTier` (cold / warm / hot on the 0–100 scale)
- `Channel` enum for web chat, WhatsApp, email, Instagram DMs, Shopify, and voice
- Constant-time verification of `SimplyBoost-Signature: t=<unix>,v1=<hex>` webhook headers (HMAC-SHA256 of `<t>.<raw body>`) with 5-minute replay protection
- No third-party dependencies (Phobos only)

## Installation

```sh
dub add simplyboost
```

## Usage

```d
import std.stdio;
import simplyboost;

void main()
{
    auto client = Client("your-api-key");

    // List hot leads (score >= 70)
    auto res = client.listLeads(70);
    writeln(res.status, " ", res.body);

    // Verify an incoming webhook
    enum secret = "whsec_your_webhook_secret";
    enum header = "t=1700000000,v1=..."; // value of the SimplyBoost-Signature header
    enum rawBody = `{"event":"lead.created"}`;
    if (verifyWebhook(secret, rawBody, header, 1_700_000_010))
        writeln("authentic webhook");

    writeln(leadTier(82)); // hot
}
```

## Learn More

Start a 7-day free trial at [https://simplyboost.io](https://simplyboost.io).

## License

MIT — © Crux Digits B.V. ([simplyboost.io](https://simplyboost.io))
