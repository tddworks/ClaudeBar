// The wallet names its own currency. An account that never added credit has a
// null wallet, which is an empty balance and not an unreadable answer. Keep
// decimal strings intact for Swift.
function read(response) {
    const body = response.json;
    const invalid = { error: { parseFailed: "Invalid Anubis Router credits response" } };
    if (!body || typeof body !== "object" || Array.isArray(body)) return invalid;
    if (body.wallet === null) return credits("0", "USD");

    const wallet = body.wallet;
    if (!wallet || typeof wallet !== "object" || !amount(wallet.balance)) return invalid;
    if (typeof wallet.currency !== "string" || !wallet.currency.trim()) return invalid;
    return credits(wallet.balance, wallet.currency);
}

function credits(money, currency) {
    return { quotas: [{ type: "model", name: "Credits", left: { money, currency } }] };
}

function amount(value) {
    if (typeof value === "number") return isFinite(value);
    return typeof value === "string" && isFinite(Number(value)) && /^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/.test(value);
}
