const fs = require('fs');

const config = require('./translator_config.json');

const OPENAI_BASE_URL = config.openaiBaseUrl ?? 'https://api.openai.com/v1';
const OPENAI_API_KEY = config.openaiApiKey;
const OPENAI_MODEL = config.openaiModel ?? 'gpt-5-mini';

const TARGET_LANGUAGE = process.argv[2];
const TARGET_LANGUAGE_NAME = process.argv[3];

const BATCH_SIZE = 128;
const RETRY_DELAY_MS = 3000;
const MAX_CONSECUTIVE_FAILURES = 3;

const humanMadeLocalizations = ['en', 'ru']; // we'll pass multiple localizations to model for better context

if (!TARGET_LANGUAGE) {
    console.error('TARGET_LANGUAGE environment variable is required');
    process.exit(1);
}

if (!OPENAI_API_KEY) {
    console.warn('OPENAI_API_KEY is not set, requests may fail');
}

function getLocalizationPath(languageKey) {
    return `assets/l10n/intl_${languageKey}.arb`;
}

function getLocalization(languageKey) {
    return JSON.parse(fs.readFileSync(getLocalizationPath(languageKey), 'utf-8'));
}

function getLocalizationIfExists(languageKey) {
    if (!fs.existsSync(getLocalizationPath(languageKey))) return {};
    return getLocalization(languageKey);
}

function isMetadataKey(key) {
    return /^@\w/.test(key);
}

// Metadata keys like "@foo" describe the string key "foo"
function getBaseKey(key) {
    return key.startsWith('@') ? key.slice(1) : key;
}

function extractJson(textResponse) {
    const fenced = textResponse.match(/```(?:json)?\s*([\s\S]*?)\s*```/i);
    const candidate = (fenced ? fenced[1] : textResponse).trim();

    try {
        return JSON.parse(candidate);
    } catch {
        const start = candidate.indexOf('{');
        const end = candidate.lastIndexOf('}');
        if (start === -1 || end <= start) throw new Error('no JSON object found in response');
        return JSON.parse(candidate.slice(start, end + 1));
    }
}

const sourceLocalization = getLocalization(humanMadeLocalizations[0]);
let targetLocalization = getLocalizationIfExists(TARGET_LANGUAGE);

const targetLen = Object.keys(sourceLocalization).filter((key) => !key.startsWith('@')).length;

function getTranslatedCount() {
    return Object.keys(sourceLocalization).filter((key) =>
        !key.startsWith('@') &&
        typeof targetLocalization[key] === 'string' &&
        targetLocalization[key].length > 0
    ).length;
}

function getPendingKeys() {
    return Object.keys(sourceLocalization).filter((key) =>
        !key.startsWith('@') &&
        (typeof targetLocalization[key] !== 'string' || targetLocalization[key].length === 0)
    );
}

function saveLocalization() {
    targetLocalization['@@locale'] = TARGET_LANGUAGE;
    targetLocalization['@@last_modified'] = new Date().toISOString();

    const output = {
        ...targetLocalization,
        ...Object.fromEntries(
            Object.entries(sourceLocalization).filter(([key]) => isMetadataKey(key))
        ),
    };

    fs.writeFileSync(getLocalizationPath(TARGET_LANGUAGE), JSON.stringify(output, null, '\t'));
}

async function batchTranslate(batch) {
    const keySet = new Set(batch);
    const sections = [];

    for (const localeCode of humanMadeLocalizations) {
        const locale = getLocalization(localeCode);
        const entries = Object.entries(locale).filter(([key]) => keySet.has(getBaseKey(key)));

        sections.push(`Translation file intl_${localeCode}.arb:\n\`\`\`json\n${JSON.stringify(Object.fromEntries(entries), null, '\t')}\n\`\`\`\n---`);
    }

    const modelInput = sections.join('\n').trim();

    let response;
    try {
        response = await fetch(`${OPENAI_BASE_URL}/chat/completions`, {
            headers: {
                'Authorization': `Bearer ${OPENAI_API_KEY}`,
                'Content-Type': 'application/json'
            },
            method: 'POST',
            body: JSON.stringify({
                model: OPENAI_MODEL,
                messages: [
                    {
                        role: 'system',
                        content: `You are a professional linguist, specialized in translating User Interfaces.

You are translating UI strings for project 'Extera', a chat client app for the 'Matrix' protocol.

You will be provided ${humanMadeLocalizations.length} JSON translation files, each containing ${batch.length} string keys in a different language.
Based on provided translations, you need to translate each string into ${TARGET_LANGUAGE_NAME ?? `language, which two-letter code is ${TARGET_LANGUAGE}`}.

**Your output is expected to be a single JSON object**, which has exactly the same string keys as the provided files, but only the string keys. Do not include metadata keys (keys starting with '@') in your output. Wrap your JSON output in a Markdown codeblock.

You are not talking to a user, but an automated system which will detect your JSON response.`
                    },
                    {
                        role: 'user',
                        content: modelInput
                    }
                ]
            })
        });
    } catch (error) {
        console.error(`Failed to request chat completions: ${error.message}`);
        return false;
    }

    if (!response.ok) {
        console.error(`Failed to request chat completions (${response.status} ${response.statusText}): ${await response.text()}`);
        return false;
    }

    let jsonResponse;
    try {
        jsonResponse = await response.json();
    } catch (error) {
        console.error(`Failed to parse chat completions response: ${error.message}`);
        return false;
    }

    const textResponse = jsonResponse.choices?.[0]?.message?.content;

    if (typeof textResponse !== 'string') {
        console.error('content is not string');
        return false;
    }

    console.log(textResponse);

    if (jsonResponse.usage) {
        console.log(`[Token usage] prompt: ${jsonResponse.usage.prompt_tokens} | completion: ${jsonResponse.usage.completion_tokens} | total: ${jsonResponse.usage.total_tokens}`);
    }

    let translation;
    try {
        translation = extractJson(textResponse);
    } catch (error) {
        console.error(`Failed to parse model response: ${error.message}`);
        return false;
    }

    let applied = 0;

    for (const [key, value] of Object.entries(translation)) {
        if (!keySet.has(key) || typeof value !== 'string' || value.length === 0) continue;

        targetLocalization[key] = value;
        applied++;
    }

    if (applied === 0) {
        console.error('Model response did not contain any requested translations');
        return false;
    }

    return true;
}

async function translationLoop() {
    let consecutiveFailures = 0;

    while (true) {
        const pendingKeys = getPendingKeys();
        const currentLen = getTranslatedCount();

        if (pendingKeys.length === 0) {
            console.log('Done');
            return;
        }

        console.log(`Sending batch request... [${currentLen} / ${targetLen}]`);

        const success = await batchTranslate(pendingKeys.slice(0, BATCH_SIZE));
        const newLen = getTranslatedCount();

        saveLocalization();
        console.log(`${newLen} out of ${targetLen} keys translated.`);

        if (!success || newLen === currentLen) {
            consecutiveFailures++;
            if (consecutiveFailures >= MAX_CONSECUTIVE_FAILURES) {
                console.error(`No progress after ${consecutiveFailures} consecutive attempts, aborting.`);
                process.exitCode = 1;
                return;
            }
        } else {
            consecutiveFailures = 0;
        }

        await new Promise((resolve) => setTimeout(resolve, RETRY_DELAY_MS));
    }
}

translationLoop().catch((error) => {
    console.error(error);
    process.exitCode = 1;
});
