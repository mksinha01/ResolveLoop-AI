export async function POST(request) {
  const reply = (data, status = 200) =>
    Response.json(data, { status, headers: { "Cache-Control": "no-store" } });

  try {
    const body = await request.json();
    const email = String(body?.email || "").trim();
    const message = String(body?.message || "").trim();
    const rating = Number(body?.rating);

    // Validate customer input
    if (
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      email.length > 254 ||
      !message ||
      message.length > 1000
    ) {
      return reply({ error: "Valid email and feedback are required" }, 400);
    }

    if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
      return reply({ error: "Invalid rating" }, 400);
    }

    // Server-side secrets
    const webhookUrl = process.env.N8N_WEBHOOK_URL;
    const apiKey = process.env.N8N_API_KEY;

    if (!webhookUrl || !apiKey) {
      return reply({ error: "Server configuration error" }, 500);
    }

    // Securely forward request to n8n
    const response = await fetch(webhookUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-API-Key": apiKey,
      },
      body: JSON.stringify({ email, message, rating }),
      redirect: "error",
      signal: AbortSignal.timeout(50000),
    });

    if (response.status === 429) {
      return reply({ error: "Too many requests. Try again later." }, 429);
    }

    if (!response.ok) {
      console.error("n8n status:", response.status);
      return reply({ error: "Could not confirm feedback delivery" }, 502);
    }

    const raw = await response.json();
    const result = Array.isArray(raw) ? raw[0] : raw;
    const ticketId =
      result?.ticket_id ??
      result?.ticketId ??
      result?.data?.ticket_id ??
      result?.data?.ticketId;

    if (!ticketId) {
      return reply({ error: "Ticket creation not confirmed" }, 502);
    }

    return reply({ success: true, ticket_id: ticketId }, response.status);
  } catch (error) {
    if (error instanceof SyntaxError) {
      return reply({ error: "Invalid JSON" }, 400);
    }
    console.error("Feedback request failed:", error.name);
    return reply({ error: "Could not confirm feedback delivery" }, 502);
  }
}
