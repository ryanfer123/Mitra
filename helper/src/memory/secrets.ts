/**
 * Catches lines that must never be written into memory: keys, passwords, codes, card and ID numbers.
 *
 * Where it fits: every line that goes into a memory file passes through looksSecret() first, whether
 * the learning pass wrote it or the user asked Mitra to remember it. The model is told the same
 * rule, but this check doesn't depend on the model listening.
 *
 * It errs on the careful side: a refused line is only a missed memory, a saved secret is a leak.
 */

/** Keys and tokens whose shape gives them away. */
const KEY_SHAPES = [
  /\bsk-[A-Za-z0-9_-]{12,}/, // OpenAI and many others
  /\bsk-ant-[A-Za-z0-9_-]{8,}/,
  /\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}/, // GitHub
  /\bgithub_pat_[A-Za-z0-9_]{20,}/,
  /\b(?:AKIA|ASIA)[0-9A-Z]{16}\b/, // AWS, long-lived and temporary
  /(?<![A-Za-z0-9/+])(?=[A-Za-z0-9/+]*\d)(?=[A-Za-z0-9/+]*[a-z])(?=[A-Za-z0-9/+]*[A-Z])[A-Za-z0-9/+]{40}(?![A-Za-z0-9/+])/, // AWS secret
  /\b(?:sk|rk|pk)_(?:live|test)_[A-Za-z0-9]{10,}/, // Stripe
  /\bGOCSPX-[A-Za-z0-9_-]{10,}/, // a Google OAuth client secret, as Gmail sign-in uses
  /\b[A-Z][A-Z0-9_]*(?:KEY|SECRET|TOKEN|PASSWORD|PASS)\s*=\s*\S+/, // OPENAI_API_KEY=sk-...
  /\b[a-z]{2,6}_(?=[A-Za-z0-9]*\d)[A-Za-z0-9]{16,}\b/, // hf_..., fa_..., vrc_... style keys
  /\b(?=[A-Z2-7]*[2-7])[A-Z2-7]{16,32}\b/, // an authenticator app's secret (base32)
  /\bxox[abprs]-[A-Za-z0-9-]{10,}/, // Slack
  /\bAIza[0-9A-Za-z_-]{30,}/, // Google
  /-----BEGIN [A-Z ]*PRIVATE KEY-----/,
  /\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}/, // a signed web token
];

/** Words that say a secret follows, such as "my password is". */
const SECRET_WORDS =
  /\b(passwords?|passcodes?|passphrases?|passwd|pwd|pw|pin(?: number)?|mpin|otp|2fa(?: code)?|one[- ]time (?:code|password)|verification code|security code|access code|cvv|cvc|api[- ]?keys?|secret keys?|client secret|secret|access tokens?|auth tokens?|recovery (?:phrase|codes?)|seed phrase|private key|combination|combo|login|credentials)\b/i;
/** Codes that open a door or a network, said as "the gate code is 4821". */
const ENTRY_CODE = /\b(?:door|gate|lock|locker|alarm|garage|safe|entry|building|wi-?fi|wireless) (?:codes?|passwords?|pins?)\b/i;
/**
 * Words that tell what is said after "is" is not the secret itself: "the OTP is sent by SMS", "my
 * API key is in 1Password".
 */
const NOT_A_VALUE =
  "(?:in|on|at|inside|sent|stored|saved|kept|managed|handled|via|by|from|with|enabled|disabled|required|needed|not|never|always|set up|written down|done|ready|working|broken|fixed|live|shipped|merged|a|an|the|for|to|how|what|why|when|where|that)\\b";
/**
 * ...followed by a value: "is x", "'s x", ": x", "= x", or a bare word with a digit in it ("my pin
 * 4821"). "Jai keeps his passwords in 1Password" has none.
 */
const AFTER_SECRET_WORD = new RegExp(
  `(?:${SECRET_WORDS.source}|${ENTRY_CODE.source})(?:\\s*(?:['’]s|is|was|:|=)\\s*(?!${NOT_A_VALUE})\\S|\\s+(?=\\S*\\d)[^\\s,.]{3,})`,
  "i",
);

/**
 * The secret word, a few words, then the value: "the password to his laptop is alex2024",
 * "password for gmail: hunter2", "Gmail password changed to Hunter2024".
 */
const SECRET_LATER = new RegExp(
  `${SECRET_WORDS.source}[^.!?\\n]{0,30}?(?:\\s(?:is|was|are|changed to|set to|it's)\\s+|\\s*[:=]\\s*)(?!${NOT_A_VALUE})\\S`,
  "i",
);
/** "Wi-Fi: HomeNet / sunshine123", a network with its password. */
const WIFI_PAIR = /\bwi-?fi\b[^\n]{0,30}\/\s*\S*\d/i;
/** The value first: "hunter2 is my Netflix password". */
const VALUE_FIRST = /\b\S*\d\S*\s+(?:is|was)\s+(?:my|the|his|her|our|their)\s+(?:[\w-]+\s+){0,3}(?:password|passcode|pin|code|combination)\b/i;
/** "the code is 482913", "His 2FA code was 123456": a code with digits. */
const CODE_VALUE = /\bcodes?\s*(?:is|was|:|=)\s*\S*\d/i;
/** Numbers that name a person to a government or a bank, said with their name. */
const NAMED_NUMBERS = [
  /\b(?:aadhaa?r|uid)\b[^\d]{0,20}\d{12}\b/i,
  /\b(?:ssn|social security)\b[^\d]{0,20}\d{9}\b/i,
  /\bpassport\b[^\n]{0,20}\b[A-Z]\d{7}\b/i,
  /\b(?:account|a\/c|acct)(?: number| no\.?)?\b[^\d]{0,20}\d{8,18}\b/i,
];
/** Parts that look like secrets and aren't, taken out before checking. */
const NOT_SECRETS = [
  /\b(?:pin ?code|pincode|postal code|zip(?: code)?)\s*(?:is|:)?\s*\d{5,6}\b/gi, // an Indian PIN code is a postcode
  /\b\d{3}-\d{7}-\d{7}\b/g, // an Amazon order number
  /\b[0-9a-f]{40}\b/g, // a git commit
];

/** A UUID names a project or a file, not a secret. */
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** A long run of letters and digits mixed together, like a key nobody named. */
function hasOpaqueToken(text: string): boolean {
  for (const word of text.match(/[A-Za-z0-9_-]{28,}/g) ?? []) {
    if (UUID.test(word)) continue;
    // A name made of plain parts, such as gpt-5.2-codex-mini-2026-12-01-preview, is no key.
    const parts = word.split(/[-_]/);
    if (parts.length >= 3 && parts.every((p) => /^[A-Za-z]*$/.test(p) || /^\d*$/.test(p))) continue;
    if (/\d/.test(word) && /[A-Za-z]/.test(word)) return true;
  }
  return false;
}

/** The Luhn check that every real card number passes. */
function passesLuhn(digits: string): boolean {
  let sum = 0;
  for (let i = 0; i < digits.length; i++) {
    let d = Number(digits[digits.length - 1 - i]);
    if (i % 2 === 1) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 === 0;
}

/** Card numbers (13 to 19 digits that pass Luhn), and ID numbers such as Aadhaar or SSN. */
function hasNumberThatIdentifies(text: string): boolean {
  for (const run of text.match(/\d[\d -]{10,22}\d/g) ?? []) {
    const digits = run.replace(/\D/g, "");
    // A card said with its expiry or security code after it is one longer run, so try every
    // length from the start too.
    for (let length = 13; length <= Math.min(19, digits.length); length++) {
      if (passesLuhn(digits.slice(0, length))) return true;
    }
    if (/^\d{4}[ -]\d{4}[ -]\d{4}$/.test(run.trim())) return true; // Aadhaar
  }
  if (/\b\d{3}-\d{2}-\d{4}\b/.test(text)) return true; // US social security number
  if (/\b[A-Z]{5}\d{4}[A-Z]\b/.test(text)) return true; // Indian PAN
  if (/\b(?!OD)[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){3,7}\b/.test(text)) return true; // IBAN (not a Flipkart "OD…" order)
  return false;
}

/** True when the line holds, or seems to hold, something secret. */
export function looksSecret(raw: string): boolean {
  const text = NOT_SECRETS.reduce((t, pattern) => t.replace(pattern, " "), raw);
  return (
    KEY_SHAPES.some((shape) => shape.test(text)) ||
    AFTER_SECRET_WORD.test(text) ||
    SECRET_LATER.test(text) ||
    VALUE_FIRST.test(text) ||
    WIFI_PAIR.test(text) ||
    CODE_VALUE.test(text) ||
    NAMED_NUMBERS.some((shape) => shape.test(text)) ||
    hasOpaqueToken(text) ||
    hasNumberThatIdentifies(text)
  );
}
