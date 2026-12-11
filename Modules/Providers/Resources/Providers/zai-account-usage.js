// Z.ai's usage monitor — what the account used, read into period usage
// (account-usage design §4). The answer is columns: `x_time` labels beside
// each model's `tokensUsage`. A label with a time is an hour, a bare date a
// day, on the platform's clock. A period that used nothing is left out. A
// refused answer, or columns that don't line up, is thrown — never read as
// an account that used nothing.
function read(response) {
    const answer = response.json;
    const data = answer && answer.data;
    if (!data || answer.success === false || !Array.isArray(data.x_time)) throw new Error("Invalid usage answer");
    if (!Array.isArray(data.modelDataList)) throw new Error("The usage answer has no models");
    const periods = [];
    for (const row of data.modelDataList) {
        if (!Array.isArray(row.tokensUsage) || row.tokensUsage.length !== data.x_time.length) {
            throw new Error("The usage of " + row.modelName + " doesn't line up with its times");
        }
        row.tokensUsage.forEach(function (tokens, i) {
            if (tokens) periods.push({ start: data.x_time[i], model: row.modelName, tokens: { total: tokens } });
        });
    }
    return { periods: periods };
}
