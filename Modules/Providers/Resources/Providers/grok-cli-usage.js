// `grok usage --json`: one limit, named by its period. The CLI's output is one
// text, so a notice it prints around the JSON is skipped.
function read(response) {
    const output = typeof response.text === 'string' ? response.text : '';
    let usage = null;
    try { usage = JSON.parse(output.slice(output.indexOf('{'), output.lastIndexOf('}') + 1)); } catch (_) {}
    if (usage === null || typeof usage !== 'object') {
        return /not signed in/i.test(output)
            ? {error: {sessionExpired: 'Run `grok login` in terminal to log in again.'}}
            : {error: {parseFailed: '`grok usage` did not answer with JSON'}};
    }
    // No percentage is not a full allowance.
    if (usage.status !== 'ok' || typeof usage.usedPercent !== 'number') {
        return {error: {parseFailed: '`grok usage` reported no usage for this account'}};
    }
    const text = value => typeof value === 'string' ? value.trim() : '';
    const period = text(usage.period).toLowerCase();
    const quota = {percentRemaining: Math.max(-100, 100 - usage.usedPercent)};
    if (period === 'weekly') {
        quota.type = 'weekly';
        quota.windowSeconds = 604800;
    } else {
        // A month's length isn't stated, and a period it doesn't name is just "Usage".
        quota.type = 'time';
        quota.name = period === 'monthly' ? 'Monthly' : period === 'daily' ? 'Daily' : 'Usage';
    }
    const resetsAt = Date.parse(text(usage.resetsAt));
    if (Number.isFinite(resetsAt)) quota.resetsAt = resetsAt / 1000;
    const result = {quotas: [quota]};
    if (text(usage.plan)) result.plan = text(usage.plan);
    return result;
}
