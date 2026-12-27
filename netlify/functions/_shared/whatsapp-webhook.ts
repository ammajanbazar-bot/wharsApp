import type { Handler } from "@netlify/functions";
import crypto from "crypto";

const VERIFY_TOKEN = process.env.WEBHOOK_VERIFY_TOKEN;
const APP_SECRET = process.env.META_APP_SECRET;

function isValidSignature(rawBody: string | null, signatureHeader: string | undefined): boolean {
  if (!APP_SECRET) return true;
  if (!rawBody || !signatureHeader) return false;

  const expected =
    "sha256=" + crypto.createHmac("sha256", APP_SECRET).update(rawBody).digest("hex");

  const a = Buffer.from(expected, "utf8");
  const b = Buffer.from(signatureHeader, "utf8");
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

export const handler: Handler = async (event) => {
  if (event.httpMethod === "GET") {
    const params = event.queryStringParameters || {};
    const mode = params["hub.mode"];
    const token = params["hub.verify_token"];
    const challenge = params["hub.challenge"];

    if (mode === "subscribe" && token && VERIFY_TOKEN && token === VERIFY_TOKEN) {
      return {
        statusCode: 200,
        headers: { "Content-Type": "text/plain; charset=utf-8" },
        body: challenge ?? "",
      };
    }

    return {
      statusCode: 403,
      headers: { "Content-Type": "text/plain; charset=utf-8" },
      body: "Verification failed",
    };
  }

  if (event.httpMethod === "POST") {
    const sig = event.headers["x-hub-signature-256"] || event.headers["X-Hub-Signature-256"];
    const rawBody = event.body ? (event.isBase64Encoded ? Buffer.from(event.body, "base64").toString("utf8") : event.body) : null;

    if (!isValidSignature(rawBody, sig)) {
      return {
        statusCode: 401,
        headers: { "Content-Type": "text/plain; charset=utf-8" },
        body: "Invalid signature",
      };
    }

    // TODO: Parse incoming WhatsApp events and store/process via Supabase
    return {
      statusCode: 200,
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ received: true }),
    };
  }

  return {
    statusCode: 405,
    headers: { "Content-Type": "text/plain; charset=utf-8" },
    body: "Method not allowed",
  };
};
