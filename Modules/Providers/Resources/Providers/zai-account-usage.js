// Z.ai's usage monitor — what the account used, read into period usage
// (account-usage design §4). The answer is columns: `x_time` labels beside
// each model's `tokensUsage`. A label with a time is an hour, a bare date a
// day, on the platform's clock. A period that used nothing is left out, and
// a refused answer is thrown — never an empty series.
function read(response) {
    const answer = response.json;
    const data = answer && answer.data;
    if (!data || answer.success === false || !Array.isArray(data.x_time)) throw new Error("Invalid usage answer");
    const periods = [];
    for (const row of data.modelDataList || []) {
        (row.tokensUsage || []).forEach(function (tokens, i) {
            const label = data.x_time[i];
            if (label && tokens) periods.push({ start: label, model: row.modelName, tokens: { total: tokens } });
        });
    }
    return { periods: periods };
}
