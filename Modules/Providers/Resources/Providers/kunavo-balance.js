// A monthly budget never stands in for a missing wallet. Read the whole
// response before returning any rows. All amounts here are JSON numbers.
function read(response) {
    const body = response.json;
    const invalid = { error: { parseFailed: "Invalid Kunavo balance response" } };
    const amount = value => Number.isFinite(value) && value >= 0;
    if (!body || body.object !== "balance" || !amount(body.available_usd)) return invalid;

    const quotas = [{ type: "model", name: "Available", left: { money: body.available_usd, currency: "USD" } }];
    const key = body.api_key || {};
    const limits = [
        ["Key monthly", key.monthly_limit],
        ["Group monthly", key.group_monthly_limit],
        ["Account monthly", body.account && body.account.monthly_cap]
    ];
    for (const [label, limit] of limits) {
        if (limit == null) continue;
        const total = limit.limit_usd, remaining = limit.remaining_usd;
        if (!amount(total) || !amount(remaining) || remaining > total) return invalid;
        // A zero ceiling pauses spending. It has no meaningful percentage.
        const left = { money: remaining, currency: "USD" };
        if (total > 0) left.of = total;
        const name = total === 0 ? label + " ($0 limit)" : label;
        const row = { type: "model", name, left };
        if (limit.resets_at != null) {
            if (typeof limit.resets_at !== "string") return invalid;
            row.resetsAt = Date.parse(limit.resets_at) / 1000;
            if (!Number.isFinite(row.resetsAt)) return invalid;
        }
        quotas.push(row);
    }
    return { quotas };
}
