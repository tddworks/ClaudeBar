// CodeBuddy's "packages & credits" summary. Every capacity is a decimal
// string; sum the packages' cycle capacities and keep the decimal text for
// Swift. No reset or window is reported, so none is invented.
function read(response) {
    const body = response.json;
    const object = value => value !== null && typeof value === "object" && !Array.isArray(value);
    if (!object(body)) return {error: {parseFailed: "Failed to parse CodeBuddy response"}};
    if (body.code !== 0) return {error: {parseFailed: "CodeBuddy API error: " + (body.msg || "Unknown error")}};
    const data = body.data;
    if (!object(data)) return {error: "noData"};

    const number = value => {
        if (typeof value === "number") return Number.isFinite(value) ? value : NaN;
        if (typeof value === "string" && /^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(value.trim()))
            return Number(value);
        return NaN;
    };
    const packages = Array.isArray(data.Packages) ? data.Packages : [];
    let remain = 0, total = 0, counted = 0;
    for (const item of packages) {
        if (!object(item)) continue;
        const left = number(item.CycleRemainCapacity), size = number(item.CycleTotalCapacity);
        if (!Number.isFinite(left) || left < 0 || !Number.isFinite(size) || size < 0) continue;
        remain += left;
        total += size;
        counted += 1;
    }
    if (!counted) {
        const balance = number(data.TotalCredits);
        if (!Number.isFinite(balance) || balance < 0) return {quotas: []};
        return {quotas: [creditQuota(balance, null, data)]};
    }
    if (total <= 0 && remain <= 0) return {quotas: []};
    return {quotas: [creditQuota(remain, total > 0 ? total : null, data)]};
}

function creditQuota(remain, total, data) {
    const round = value => Math.round(value * 100) / 100;
    const left = {money: String(round(remain)), currency: "credits"};
    if (total !== null && total > 0) left.of = String(round(total));
    const plan = typeof data.SubscriptionPackageName === "string" && data.SubscriptionPackageName.trim()
        ? data.SubscriptionPackageName.trim() : null;
    const parts = [];
    if (plan) parts.push(plan);
    parts.push(total !== null && total > 0
        ? round(remain) + " / " + round(total) + " credits"
        : round(remain) + " credits");
    return {type: "time", name: "Credits", left: left, resetText: parts.join(" · ")};
}
