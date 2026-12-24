// openui-threejs/node_modules/@openuidev/lang-core/dist/validation-DA3o_HZM.mjs
import { literal, object, z } from "zod/v4";
var reactiveSchemas = /* @__PURE__ */ new WeakSet();
function markReactive(schema) {
  reactiveSchemas.add(schema);
}
function isReactiveSchema(schema) {
  return typeof schema === "object" && schema !== null && reactiveSchemas.has(schema);
}
function reactive(schema) {
  markReactive(schema);
  return schema;
}
var promptNames = /* @__PURE__ */ new WeakMap();
var jsonSchemaNames = /* @__PURE__ */ new WeakMap();
function tagSchemaId(schema, id) {
  promptNames.set(schema, id);
  jsonSchemaNames.set(schema, id);
}
function tagPromptName(schema, id) {
  promptNames.set(schema, id);
}
var actionRefTags = /* @__PURE__ */ new WeakMap();
function actionRef(name, data) {
  actionRefTags.set(data, name);
  return data;
}
function copySchemaTags(from, to) {
  const id = promptNames.get(from);
  if (id) promptNames.set(to, id);
  const action2 = actionRefTags.get(from);
  if (action2) actionRefTags.set(to, action2);
}
function assertV4Schema(schema, componentName) {
  if (schema != null && typeof schema === "object" && "_def" in schema && !("_zod" in schema)) throw new Error(`[OpenUI] Component "${componentName}" was defined with a Zod 3 schema. OpenUI requires Zod 4 schemas. If you're on zod@3.25+, import from "zod/v4" instead of "zod". See: https://zod.dev/v4/versioning`);
}
function getZodDef(schema) {
  return schema?._zod?.def;
}
function getZodType(schema) {
  return getZodDef(schema)?.type;
}
function isOptionalType(schema) {
  const type = getZodType(schema);
  return type === "optional" || type === "default" || type === "nullable";
}
function unwrap(schema) {
  let s = schema;
  let def = getZodDef(s);
  while (def?.type === "optional" || def?.type === "default" || def?.type === "nullable") {
    s = def.innerType;
    def = getZodDef(s);
  }
  return s;
}
function isArrayType(schema) {
  return getZodType(unwrap(schema)) === "array";
}
function getArrayInnerType(schema) {
  const def = getZodDef(unwrap(schema));
  if (def?.type === "array") return def.element ?? def.innerType;
}
function getEnumValues(schema) {
  const def = getZodDef(unwrap(schema));
  if (def?.type !== "enum") return void 0;
  if (Array.isArray(def.values)) return def.values;
  if (def.entries && typeof def.entries === "object") return Object.keys(def.entries);
}
function getSchemaId(schema, reg) {
  try {
    const meta = reg?.get(schema);
    if (meta?.id) return meta.id;
  } catch {
  }
  if (typeof schema === "object" && schema !== null) return promptNames.get(schema);
}
function getUnionOptions(schema) {
  const def = getZodDef(schema);
  if (def?.type === "union" && Array.isArray(def.options)) return def.options;
}
function getObjectShape(schema) {
  const def = getZodDef(schema);
  if (def?.type === "object" && def.shape && typeof def.shape === "object") return def.shape;
}
function resolveTypeAnnotation(schema, reg) {
  const isReactive = isReactiveSchema(schema);
  const baseType = resolveBaseType(unwrap(schema), reg);
  if (!baseType) return void 0;
  return isReactive ? `$binding<${baseType}>` : baseType;
}
function resolveBaseType(inner, reg) {
  const actionRef2 = typeof inner === "object" && inner !== null && actionRefTags.get(inner);
  if (actionRef2) return `@${actionRef2}`;
  const directId = getSchemaId(inner, reg);
  if (directId) return directId;
  const unionOpts = getUnionOptions(inner);
  if (unionOpts) {
    const names = unionOpts.map((o) => resolveTypeAnnotation(o, reg)).filter(Boolean);
    if (names.length > 0) return names.join(" | ");
  }
  if (isArrayType(inner)) {
    const arrayInner = getArrayInnerType(inner);
    if (!arrayInner) return void 0;
    const innerType = resolveTypeAnnotation(arrayInner, reg);
    if (innerType) return getUnionOptions(unwrap(arrayInner)) !== void 0 ? `(${innerType})[]` : `${innerType}[]`;
    return;
  }
  const zodType = getZodType(inner);
  if (zodType === "string") return "string";
  if (zodType === "number") return "number";
  if (zodType === "boolean") return "boolean";
  if (zodType === "any") return "any";
  if (zodType === "record") {
    const def = getZodDef(inner);
    return `Record<${resolveTypeAnnotation(def?.keyType, reg) ?? "string"}, ${resolveTypeAnnotation(def?.valueType, reg) ?? "any"}>`;
  }
  const enumVals = getEnumValues(inner);
  if (enumVals) return enumVals.map((v) => `"${v}"`).join(" | ");
  if (zodType === "literal") {
    const vals = getZodDef(inner)?.values;
    if (Array.isArray(vals) && vals.length === 1) {
      const v = vals[0];
      return typeof v === "string" ? `"${v}"` : String(v);
    }
  }
  const shape = getObjectShape(inner);
  if (shape) return `{${Object.entries(shape).map(([name, fieldSchema]) => {
    const opt = isOptionalType(fieldSchema) ? "?" : "";
    const fieldType = resolveTypeAnnotation(fieldSchema, reg);
    return fieldType ? `${name}${opt}: ${fieldType}` : `${name}${opt}`;
  }).join(", ")}}`;
  return "any";
}
function analyzeFields(shape, reg) {
  return Object.entries(shape).map(([name, schema]) => ({
    name,
    isOptional: isOptionalType(schema),
    isArray: isArrayType(schema),
    typeAnnotation: resolveTypeAnnotation(schema, reg)
  }));
}
function buildSignature(componentName, fields) {
  return `${componentName}(${fields.map((f2) => {
    if (f2.typeAnnotation) return f2.isOptional ? `${f2.name}?: ${f2.typeAnnotation}` : `${f2.name}: ${f2.typeAnnotation}`;
    if (f2.isArray) return f2.isOptional ? `[${f2.name}]?` : `[${f2.name}]`;
    return f2.isOptional ? `${f2.name}?` : f2.name;
  }).join(", ")})`;
}
function schemaSignature(name, params, returns, reg) {
  const signature = buildSignature(name, analyzeFields(params._zod.def.shape, reg));
  const type = returns && resolveTypeAnnotation(returns, reg);
  return type ? `${signature} → ${type}` : signature;
}
function assertParamsObject(params, name) {
  assertV4Schema(params, name);
  if (params?._zod?.def.type !== "object") throw new Error(`[OpenUI] "${name}" params must be a z.object().`);
}
function defineFunction(config) {
  assertParamsObject(config.params, config.name);
  if (config.returns) assertV4Schema(config.returns, config.name);
  return config;
}
function defineAction(config) {
  assertParamsObject(config.params, config.name);
  const data = object({
    type: literal(config.name),
    params: config.params
  });
  return {
    ...config,
    ref: actionRef(config.name, data)
  };
}
function resolveField(obj, path) {
  if (!path || obj == null) return void 0;
  if (!path.includes(".")) return obj[path];
  let cur = obj;
  for (const p of path.split(".")) {
    if (cur == null) return void 0;
    cur = cur[p];
  }
  return cur;
}
function toNumber(val) {
  if (typeof val === "number") return val;
  if (typeof val === "string") {
    const n = Number(val);
    return isNaN(n) ? 0 : n;
  }
  if (typeof val === "boolean") return val ? 1 : 0;
  return 0;
}
var sumOf = (arr) => arr.reduce((a, b) => a + toNumber(b), 0);
var elementwise = (value, fn) => Array.isArray(value) ? value.map((item) => elementwise(item, fn)) : fn(toNumber(value));
var numberOrList = () => z.union([z.number(), z.array(z.number())]);
var array = () => z.array(z.any());
var numbers = () => z.object({ numbers: z.array(z.number()) });
var builtins = [
  defineFunction({
    name: "Count",
    description: "Returns array length",
    params: z.object({ array: array() }),
    returns: z.number(),
    fn: ({ array: array2 }) => Array.isArray(array2) ? array2.length : 0
  }),
  defineFunction({
    name: "First",
    description: "Returns first element of array",
    params: z.object({ array: array() }),
    returns: z.any(),
    fn: ({ array: array2 }) => Array.isArray(array2) ? array2[0] ?? null : null
  }),
  defineFunction({
    name: "Last",
    description: "Returns last element of array",
    params: z.object({ array: array() }),
    returns: z.any(),
    fn: ({ array: array2 }) => Array.isArray(array2) ? array2[array2.length - 1] ?? null : null
  }),
  defineFunction({
    name: "Sum",
    description: "Sum of numeric array",
    params: numbers(),
    returns: z.number(),
    fn: ({ numbers: numbers2 }) => Array.isArray(numbers2) ? sumOf(numbers2) : 0
  }),
  defineFunction({
    name: "Avg",
    description: "Average of numeric array",
    params: numbers(),
    returns: z.number(),
    fn: ({ numbers: numbers2 }) => Array.isArray(numbers2) && numbers2.length ? sumOf(numbers2) / numbers2.length : 0
  }),
  defineFunction({
    name: "Min",
    description: "Minimum value in array",
    params: numbers(),
    returns: z.number(),
    fn: ({ numbers: numbers2 }) => Array.isArray(numbers2) && numbers2.length ? numbers2.reduce((acc, b) => Math.min(acc, toNumber(b)), toNumber(numbers2[0])) : 0
  }),
  defineFunction({
    name: "Max",
    description: "Maximum value in array",
    params: numbers(),
    returns: z.number(),
    fn: ({ numbers: numbers2 }) => Array.isArray(numbers2) && numbers2.length ? numbers2.reduce((acc, b) => Math.max(acc, toNumber(b)), toNumber(numbers2[0])) : 0
  }),
  defineFunction({
    name: "Sort",
    description: 'Sort array by field. Direction: "asc" (default) or "desc"',
    params: z.object({
      array: array(),
      field: z.string(),
      direction: z.enum(["asc", "desc"]).optional()
    }),
    returns: array(),
    fn: ({ array: array2, field, direction }) => {
      if (!Array.isArray(array2)) return array2;
      const f2 = String(field ?? "");
      const desc = String(direction ?? "asc") === "desc";
      return [...array2].sort((a, b) => {
        const av = f2 ? resolveField(a, f2) : a;
        const bv = f2 ? resolveField(b, f2) : b;
        const aIsNumeric = typeof av === "number" || typeof av === "string" && !isNaN(Number(av)) && av !== "";
        const bIsNumeric = typeof bv === "number" || typeof bv === "string" && !isNaN(Number(bv)) && bv !== "";
        if (aIsNumeric && bIsNumeric) {
          const diff = toNumber(av) - toNumber(bv);
          return desc ? -diff : diff;
        }
        const cmp = String(av ?? "").localeCompare(String(bv ?? ""));
        return desc ? -cmp : cmp;
      });
    }
  }),
  defineFunction({
    name: "Filter",
    description: "Filter array by field value",
    params: z.object({
      array: array(),
      field: z.string(),
      operator: z.enum([
        "==",
        "!=",
        ">",
        "<",
        ">=",
        "<=",
        "contains"
      ]),
      value: z.any()
    }),
    returns: array(),
    fn: ({ array: array2, field, operator, value }) => {
      if (!Array.isArray(array2)) return [];
      const f2 = String(field ?? "");
      const o = String(operator ?? "==");
      return array2.filter((item) => {
        const v = f2 ? resolveField(item, f2) : item;
        switch (o) {
          case "==":
            return v == value;
          case "!=":
            return v != value;
          case ">":
            return toNumber(v) > toNumber(value);
          case "<":
            return toNumber(v) < toNumber(value);
          case ">=":
            return toNumber(v) >= toNumber(value);
          case "<=":
            return toNumber(v) <= toNumber(value);
          case "contains":
            return String(v ?? "").includes(String(value ?? ""));
          default:
            return false;
        }
      });
    }
  }),
  defineFunction({
    name: "Round",
    description: "Round to N decimal places (default 0)",
    params: z.object({
      number: numberOrList(),
      decimals: z.number().optional()
    }),
    returns: numberOrList(),
    fn: ({ number, decimals }) => {
      const d = decimals != null ? toNumber(decimals) : 0;
      const factor = Math.pow(10, d);
      return elementwise(number, (n) => Math.round(n * factor) / factor);
    }
  }),
  defineFunction({
    name: "Abs",
    description: "Absolute value",
    params: z.object({ number: numberOrList() }),
    returns: numberOrList(),
    fn: ({ number }) => elementwise(number, Math.abs)
  }),
  defineFunction({
    name: "Floor",
    description: "Round down to nearest integer",
    params: z.object({ number: numberOrList() }),
    returns: numberOrList(),
    fn: ({ number }) => elementwise(number, Math.floor)
  }),
  defineFunction({
    name: "Ceil",
    description: "Round up to nearest integer",
    params: z.object({ number: numberOrList() }),
    returns: numberOrList(),
    fn: ({ number }) => elementwise(number, Math.ceil)
  }),
  {
    name: "Each",
    description: "Evaluate template for each element. varName is the loop variable — use it ONLY inside the template expression (inline). Do NOT create a separate statement for the template.",
    params: z.object({
      array: array(),
      varName: z.string(),
      template: z.any()
    }),
    lazy: true
  }
];
var BUILTINS = Object.fromEntries(builtins.map((b) => [b.name, b]));
var ACTION_STEPS = {
  Run: "run",
  ToAssistant: "continue_conversation",
  OpenUrl: "open_url",
  Set: "set",
  Reset: "reset"
};
function named(id) {
  const schema = z.any();
  tagPromptName(schema, id);
  return schema;
}
var openUrlData = () => z.object({
  type: z.literal("open_url"),
  url: z.string()
});
var toAssistantData = () => z.object({
  type: z.literal("continue_conversation"),
  context: z.string().optional()
});
var actionSchema = z.union([
  openUrlData(),
  toAssistantData(),
  z.object({
    type: z.string(),
    params: z.record(z.string(), z.any()).optional()
  })
]);
tagPromptName(actionSchema, "ActionExpression");
function action() {
  return actionSchema;
}
var steps = {
  OpenUrl: { ref: actionRef("OpenUrl", openUrlData()) },
  ToAssistant: { ref: actionRef("ToAssistant", toAssistantData()) }
};
var ACTION_DEFS = {
  ActionExpression: actionSchema,
  OpenUrl: steps.OpenUrl.ref,
  ToAssistant: steps.ToAssistant.ref
};
var builtinSteps = [
  {
    ...defineAction({
      name: "Run",
      description: "Execute a Mutation or re-fetch a Query (ref must be a declared Query/Mutation)",
      params: z.object({ ref: named("Query | Mutation") })
    }),
    lazy: true
  },
  {
    ...defineAction({
      name: "ToAssistant",
      description: 'Send a message to the assistant (for conversational buttons like "Tell me more", "Explain this"). The optional context is any value (object, array, string, number) passed to the assistant as hidden data, e.g. @ToAssistant("Show details", {orderId: 42})',
      params: z.object({
        message: z.string(),
        context: z.any().optional()
      })
    }),
    ref: steps.ToAssistant.ref,
    step: ({ message, context }) => ({
      type: ACTION_STEPS.ToAssistant,
      message: String(message ?? ""),
      context: context ?? void 0
    })
  },
  {
    ...defineAction({
      name: "OpenUrl",
      description: "Navigate to a URL",
      params: z.object({ url: z.string() })
    }),
    ref: steps.OpenUrl.ref,
    step: ({ url }) => ({
      type: ACTION_STEPS.OpenUrl,
      url: String(url ?? "")
    })
  },
  {
    ...defineAction({
      name: "Set",
      description: "Set a $variable to a specific value",
      params: z.object({
        variable: named("$variable"),
        value: z.any()
      })
    }),
    lazy: true
  },
  {
    ...defineAction({
      name: "Reset",
      description: 'Reset $variables to their declared defaults; pass several to reset each (e.g. @Reset($title, $priority) restores $title="" and $priority="medium")',
      params: z.object({ variable: named("$variable") })
    }),
    lazy: true
  }
];
var BUILTIN_STEPS = Object.fromEntries(builtinSteps.map((s) => [s.name, s]));
var callDef = (kind, def) => ({
  kind,
  params: Object.keys(def.params.shape).map((name) => ({
    name,
    required: false
  })),
  builtin: true,
  ...def.lazy ? { lazy: true } : {}
});
var BUILTIN_CALLS = new Map([
  ...builtins.map((b) => [b.name, callDef("function", b)]),
  ...builtinSteps.map((s) => [s.name, callDef("action", s)]),
  ["Action", {
    kind: "action",
    params: [{
      name: "steps",
      required: true
    }],
    builtin: true,
    lazy: true
  }]
]);
function getCallDefs(cat) {
  return cat?.callDefs ?? BUILTIN_CALLS;
}
function isBuiltin(name) {
  return BUILTIN_CALLS.has(name);
}
function isStep(name, actions) {
  return BUILTIN_CALLS.get(name)?.kind === "action" || !!actions && Object.prototype.hasOwnProperty.call(actions, name);
}
var RESERVED_CALLS = {
  Query: "Query",
  Mutation: "Mutation"
};
function isReservedCall(name) {
  return name in RESERVED_CALLS;
}
var PREFIX = "]]>openui:";
var MARKER = /^\]\]>openui:([a-z]+)(?:\?(.*))?$/;
var RETRY = /([^\n])(?=\]\]>openui:content(?:\?|\r?\n|$))/g;
var RETRY_CUT = /[^\n](\]\]>[a-z:]*)$/;
var decode = (s) => {
  try {
    return decodeURIComponent(s.replace(/\+/g, " "));
  } catch {
    return s;
  }
};
function readAttributes(query = "") {
  const out = {};
  for (const pair of query.split("&")) {
    const eq = pair.indexOf("=");
    const key = decode(eq === -1 ? pair : pair.slice(0, eq));
    if (key) out[key] = eq === -1 ? "" : decode(pair.slice(eq + 1));
  }
  return out;
}
function parseMessage(raw, { streaming } = {}) {
  if (!raw.includes("]]>")) {
    const nl = raw.lastIndexOf("\n");
    const last2 = raw.slice(nl + 1);
    return {
      content: streaming && last2 !== "" && PREFIX.startsWith(last2) ? raw.slice(0, Math.max(nl, 0)).replace(/\r$/, "") : raw,
      context: null,
      attributes: {},
      end: false
    };
  }
  let text = raw.replace(RETRY, "$1\n");
  const cut = streaming ? RETRY_CUT.exec(text) : null;
  if (cut && `${PREFIX}content`.startsWith(cut[1])) text = text.slice(0, cut.index + 1);
  const lines = text.split("\n");
  const last = lines[lines.length - 1];
  const held = streaming && last !== "" && (last.startsWith(PREFIX) || PREFIX.startsWith(last));
  if (held) lines.pop();
  const sections = [{
    kind: null,
    attributes: {},
    lines: []
  }];
  const close = () => {
    const body = sections[sections.length - 1].lines;
    if (body.length) body[body.length - 1] = body[body.length - 1].replace(/\r$/, "");
  };
  let endAt = -1;
  for (const [i, line] of lines.entries()) {
    const match = MARKER.exec(line.replace(/\r$/, ""));
    if (!match) {
      sections[sections.length - 1].lines.push(line);
      continue;
    }
    close();
    if (match[1] === "end") {
      endAt = sections.length - 1;
      if (i === lines.length - 2 && lines[i + 1] === "") break;
      continue;
    }
    sections.push({
      kind: match[1],
      attributes: readAttributes(match[2]),
      lines: []
    });
  }
  if (held) close();
  const kinds = sections.map((s) => s.kind);
  const win = Math.max(0, kinds.lastIndexOf("content"));
  const ctx = kinds.lastIndexOf("context");
  let context = ctx > win ? sections[ctx].lines.join("\n") : null;
  try {
    if (typeof context === "string") context = JSON.parse(context);
  } catch {
  }
  const winner = sections[win];
  const end = endAt >= win;
  return {
    content: winner.lines.join("\n"),
    context,
    attributes: winner.attributes,
    end
  };
}
function isElementNode(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const node2 = value;
  return node2.type === "element" && typeof node2.typeName === "string" && typeof node2.props === "object" && node2.props !== null && typeof node2.partial === "boolean";
}
function isRuntimeExpr(node2) {
  switch (node2.k) {
    case "StateRef":
    case "RuntimeRef":
    case "BinOp":
    case "UnaryOp":
    case "Ternary":
    case "Member":
    case "Index":
    case "Assign":
      return true;
    default:
      return false;
  }
}
var AST_KINDS = /* @__PURE__ */ new Set([
  "Comp",
  "Ref",
  "StateRef",
  "RuntimeRef",
  "BinOp",
  "UnaryOp",
  "Ternary",
  "Member",
  "Index",
  "Assign",
  "Str",
  "Num",
  "Bool",
  "Null",
  "Arr",
  "Obj",
  "Ph"
]);
function isASTNode(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  return AST_KINDS.has(value.k);
}
function walkAST(node2, visit) {
  const walk = (current) => {
    visit(current);
    switch (current.k) {
      case "Comp":
        current.args.forEach(walk);
        Object.values(current.mappedProps ?? {}).forEach(walk);
        break;
      case "Arr":
        current.els.forEach(walk);
        break;
      case "Obj":
        current.entries.forEach(([, value]) => walk(value));
        break;
      case "BinOp":
        walk(current.left);
        walk(current.right);
        break;
      case "UnaryOp":
        walk(current.operand);
        break;
      case "Ternary":
        walk(current.cond);
        walk(current.then);
        walk(current.else);
        break;
      case "Member":
        walk(current.obj);
        break;
      case "Index":
        walk(current.obj);
        walk(current.index);
        break;
      case "Assign":
        walk(current.value);
        break;
    }
  };
  walk(node2);
}
function toLiteralAST(value) {
  if (value === null || value === void 0) return { k: "Null" };
  if (typeof value === "string") return {
    k: "Str",
    v: value
  };
  if (typeof value === "number") return {
    k: "Num",
    v: value
  };
  if (typeof value === "boolean") return {
    k: "Bool",
    v: value
  };
  if (Array.isArray(value)) return {
    k: "Arr",
    els: value.map(toLiteralAST)
  };
  if (typeof value === "object") return {
    k: "Obj",
    entries: Object.entries(value).map(([k2, v]) => [k2, toLiteralAST(v)])
  };
  return { k: "Null" };
}
function literalValue(node2) {
  switch (node2.k) {
    case "Str":
    case "Num":
    case "Bool":
      return { v: node2.v };
    case "Null":
      return { v: null };
    case "Arr": {
      const v = [];
      for (const e of node2.els) {
        const lit = literalValue(e);
        if (!lit) return void 0;
        v.push(lit.v);
      }
      return { v };
    }
    case "Obj": {
      const v = {};
      for (const [k2, e] of node2.entries) {
        const lit = literalValue(e);
        if (!lit) return void 0;
        v[k2] = lit.v;
      }
      return { v };
    }
    default:
      return;
  }
}
var SCALAR_TYPEOFS = [
  "string",
  "number",
  "boolean"
];
var NO_PROPS = {};
var NO_REQUIRED = [];
function jsType(value) {
  return Array.isArray(value) ? "array" : typeof value;
}
function refName(s) {
  return typeof s["$ref"] === "string" ? s["$ref"].split("/").pop() : void 0;
}
function isCompositeSchema(s) {
  return "$ref" in s || "anyOf" in s || "oneOf" in s || "allOf" in s;
}
function getScalarTypeInfo(s) {
  if (Array.isArray(s["enum"])) return { enumValues: s["enum"] };
  if ("const" in s) return { enumValues: [s["const"]] };
  switch (s["type"]) {
    case "string":
      return { expectedType: "string" };
    case "number":
    case "integer":
      return { expectedType: "number" };
    case "boolean":
      return { expectedType: "boolean" };
    default:
      return {};
  }
}
function getSchemaDefaultValue(property) {
  if (!property || typeof property !== "object" || Array.isArray(property)) return;
  return property.default;
}
function getTypeFromSchema(property) {
  if (!property || typeof property !== "object" || Array.isArray(property)) return;
  const p = property;
  const ref = refName(p);
  if (ref) return ref;
  const leaf = getScalarTypeInfo(p);
  if (leaf.enumValues) return leaf.enumValues.map((v) => JSON.stringify(v)).join("|");
  if (leaf.expectedType) return leaf.expectedType;
  return typeof p.type === "string" ? p.type : void 0;
}
function buildParamsSignature(component, params) {
  return `${component}(${params.map((p) => {
    const type = getTypeFromSchema(p.schema);
    const marked = p.required ? `${p.name}*` : p.name;
    return type ? `${marked}: ${type}` : marked;
  }).join(", ")})`;
}
function checkTypeMismatch(value, info) {
  const actual = typeof value;
  if (info.enumValues) {
    if (!SCALAR_TYPEOFS.includes(actual)) return null;
    if (info.enumValues.includes(value)) return null;
    return {
      expected: `one of [${info.enumValues.map((v) => JSON.stringify(v)).join(", ")}]`,
      actual: JSON.stringify(value)
    };
  }
  if (info.expectedType && info.expectedType !== actual) return {
    expected: info.expectedType,
    actual: jsType(value)
  };
  return null;
}
function validationMessage(component, path, issue) {
  switch (issue.code) {
    case "type-mismatch":
      return `field "${path}" expects ${issue.expected} but got ${issue.actual}`;
    case "missing-required":
      return `missing required field "${path}"${issue.signature ? ` — signature: ${issue.signature}` : ""}`;
    case "null-required":
      return `required field "${path}" cannot be null${issue.signature ? ` — signature: ${issue.signature}` : ""}`;
    case "unknown-component":
      return `Unknown component "${component}" — not found in catalog or builtins${issue.available?.length ? `. Available components: ${issue.available.join(", ")}` : ""}`;
    case "inline-reserved":
      return `${component}() must be declared as a top-level statement, not used inline as a value`;
    case "excess-args":
      return `${component} takes ${issue.declared} arg(s), got ${issue.got} (${issue.got - issue.declared} excess dropped)`;
    case "unknown-function":
      return `Unknown function "@${component}": not a built-in or action step. The call evaluates to null`;
    case "query-cycle":
      return `Queries ${issue.cycle.join(", ")} read each other's results, so none of them can run first. They do not run`;
    case "no-root":
      if (issue.reason === "not-component") return "root does not evaluate to a component";
      if (issue.reason === "fallback") return `No root statement. Rendering the first statement that calls the root component ${component}`;
      return component ? `No root statement, and no statement calls the root component ${component}` : "No root statement";
  }
}
function pushValidationIssue(ctx, component, path, issue) {
  ctx.errors.push({
    code: issue.code,
    component,
    path,
    message: validationMessage(component, path, issue),
    statementId: ctx.currentStatementId,
    ...issue.code === "no-root" && issue.reason === "fallback" && { severity: "warning" }
  });
}
var INVALID = /* @__PURE__ */ Symbol("invalid");
function resolveInvalidValue(required, defaultValue) {
  if (defaultValue !== void 0) return defaultValue;
  return required ? INVALID : void 0;
}
function validateElementPosition(element, s, component, path, ctx) {
  if (isCompositeSchema(s)) return false;
  if (typeof s["type"] === "string" || Array.isArray(s["enum"]) || "const" in s) {
    pushValidationIssue(ctx, component, path, {
      code: "type-mismatch",
      expected: typeof s["type"] === "string" ? s["type"] : "a literal value",
      actual: `component "${element.typeName}"`
    });
    return true;
  }
  return false;
}
function slotRefNames(s) {
  return (s["anyOf"] ?? s["oneOf"] ?? [s]).map(refName);
}
function isOnlyComponentSlot(s, ctx) {
  const names = slotRefNames(s);
  return names.length > 0 && names.every((n) => n !== void 0 && ctx.cat?.has(n));
}
function validateObjectValue(value, s, component, path, ctx) {
  if (typeof value !== "object" || Array.isArray(value)) {
    pushValidationIssue(ctx, component, path, {
      code: "type-mismatch",
      expected: "object",
      actual: jsType(value)
    });
    return INVALID;
  }
  const obj = value;
  let out;
  const props = s["properties"] && typeof s["properties"] === "object" ? s["properties"] : NO_PROPS;
  const required = Array.isArray(s["required"]) ? s["required"] : NO_REQUIRED;
  let invalid = false;
  if (!ctx.partial) for (const key of required) {
    const present = key in obj;
    if (!present || obj[key] == null) {
      const fallback = getSchemaDefaultValue(props[key]);
      if (fallback !== void 0) {
        (out ??= { ...obj })[key] = fallback;
        continue;
      }
      pushValidationIssue(ctx, component, `${path}/${key}`, { code: present ? "null-required" : "missing-required" });
      invalid = true;
    }
  }
  for (const key of Object.keys(props)) {
    if (!(key in obj)) continue;
    const sub = props[key];
    let next = validateSchemaValue(obj[key], sub, component, `${path}/${key}`, ctx);
    if (next === INVALID) {
      next = resolveInvalidValue(required.includes(key), getSchemaDefaultValue(sub));
      if (next === INVALID) {
        invalid = true;
        continue;
      }
    }
    if (next === obj[key]) continue;
    out ??= { ...obj };
    if (next === void 0) delete out[key];
    else out[key] = next;
  }
  return invalid ? INVALID : out ?? obj;
}
function validateArrayValue(value, s, component, path, ctx) {
  if (!Array.isArray(value)) {
    pushValidationIssue(ctx, component, path, {
      code: "type-mismatch",
      expected: "array",
      actual: jsType(value)
    });
    return INVALID;
  }
  const items = s["items"];
  if (!items || typeof items !== "object" || Array.isArray(items)) return value;
  let out;
  for (let i = 0; i < value.length; i++) {
    const next = validateSchemaValue(value[i], items, component, `${path}/${i}`, ctx);
    if (next !== value[i] && !out) out = value.slice(0, i);
    if (out && next !== INVALID) out.push(next);
  }
  return out ?? value;
}
function validateLeafValue(value, s, component, path, ctx) {
  const leaf = getScalarTypeInfo(s);
  if (leaf.expectedType == null && leaf.enumValues == null) return false;
  if (leaf.enumValues && ctx.partial) return false;
  const mismatch = checkTypeMismatch(value, leaf);
  if (mismatch) {
    pushValidationIssue(ctx, component, path, {
      code: "type-mismatch",
      ...mismatch
    });
    return true;
  }
  return false;
}
function validateSchemaValue(value, schema, component, path, ctx) {
  if (!schema || typeof schema !== "object" || Array.isArray(schema)) return value;
  const s = schema;
  if (value == null) return value;
  if (isASTNode(value)) return value;
  if (isElementNode(value)) return validateElementPosition(value, s, component, path, ctx) ? INVALID : value;
  if (isCompositeSchema(s)) {
    if (!isOnlyComponentSlot(s, ctx)) return value;
    pushValidationIssue(ctx, component, path, {
      code: "type-mismatch",
      expected: slotRefNames(s).join(" | "),
      actual: Array.isArray(value) ? "array" : typeof value === "object" ? "plain object" : typeof value
    });
    return INVALID;
  }
  const type = s["type"];
  if (type === "object") return validateObjectValue(value, s, component, path, ctx);
  if (type === "array") return validateArrayValue(value, s, component, path, ctx);
  return validateLeafValue(value, s, component, path, ctx) ? INVALID : value;
}
function containsDynamicValue(v) {
  if (v == null || typeof v !== "object") return false;
  if (isASTNode(v)) return true;
  if (Array.isArray(v)) return v.some(containsDynamicValue);
  if (isElementNode(v)) return v.hasDynamicProps ?? Object.values(v.props).some(containsDynamicValue);
  const obj = v;
  if (Array.isArray(obj.steps)) return true;
  return Object.values(obj).some(containsDynamicValue);
}
function withStatementId(el, id) {
  if (el.statementId === void 0 || el.statementId === id) {
    el.statementId = id;
    return el;
  }
  return {
    ...el,
    statementId: id
  };
}
function resolveRef(name, ctx, mode) {
  if (ctx.visited.has(name) || !ctx.syms.has(name)) {
    ctx.unres.push(name);
    return mode === "expr" ? {
      k: "Ph",
      n: name
    } : null;
  }
  const target = ctx.syms.get(name);
  ctx.unreached?.delete(name);
  if (target.k === "Comp" && isReservedCall(target.name)) return {
    k: "RuntimeRef",
    n: name,
    refType: target.name === RESERVED_CALLS.Mutation ? "mutation" : "query"
  };
  const key = `${mode}:${name}`;
  const memo2 = ctx.memo ??= /* @__PURE__ */ new Map();
  if (memo2.has(key)) return memo2.get(key);
  ctx.visited.add(name);
  try {
    return withStatement(ctx, name, () => {
      const unresBefore = ctx.unres.length;
      let value = mode === "value" ? materializeValue(target, ctx) : materializeExpr(target, ctx);
      if (mode === "value" && isElementNode(value)) value = withStatementId(value, name);
      if (ctx.unres.length === unresBefore) memo2.set(key, value);
      return value;
    });
  } finally {
    ctx.visited.delete(name);
  }
}
function withStatement(ctx, id, fn) {
  const prev = ctx.currentStatementId;
  ctx.currentStatementId = id;
  try {
    return fn();
  } finally {
    ctx.currentStatementId = prev;
  }
}
function isRuntimeCall(name, ctx) {
  return getCallDefs(ctx.cat).has(name) || isReservedCall(name);
}
function nameArgs(args, params) {
  const named2 = {};
  for (let i = 0; i < params.length && i < args.length; i++) named2[params[i].name] = args[i];
  return named2;
}
function mapCallArgs(name, args, def, ctx) {
  const { params } = def;
  if (args.length > params.length) pushValidationIssue(ctx, name, "", {
    code: "excess-args",
    declared: params.length,
    got: args.length
  });
  const mapped = nameArgs(args, params);
  let invalid = false;
  const errorsBefore = ctx.errors.length;
  for (const p of params) {
    const arg = mapped[p.name];
    const lit = arg ? literalValue(arg) : { v: void 0 };
    if (!lit) continue;
    if (lit.v == null) {
      if (!p.required || p.defaultValue !== void 0) continue;
      pushValidationIssue(ctx, name, `/${p.name}`, {
        code: arg ? "null-required" : "missing-required",
        signature: buildParamsSignature(name, params)
      });
      invalid = true;
      continue;
    }
    let next = validateSchemaValue(lit.v, p.schema, name, `/${p.name}`, ctx);
    if (next === INVALID) next = resolveInvalidValue(p.required, p.defaultValue);
    if (next === INVALID) invalid = true;
    else if (next === void 0) delete mapped[p.name];
    else if (next !== lit.v) mapped[p.name] = toLiteralAST(next);
  }
  if (def.kind === "action" && ctx.errors.length > errorsBefore) invalid = true;
  return invalid ? null : mapped;
}
function materializeCall(node2, ctx, materializeArg) {
  const args = node2.args.map(materializeArg);
  const def = getCallDefs(ctx.cat).get(node2.name);
  if (!def || def.lazy) return {
    ...node2,
    args
  };
  const mappedProps = def.builtin ? nameArgs(args, def.params) : mapCallArgs(node2.name, args, def, ctx);
  if (mappedProps) return {
    ...node2,
    args,
    mappedProps
  };
  return def.kind === "action" ? {
    k: "Comp",
    name: "Action",
    args: [{
      k: "Arr",
      els: []
    }]
  } : { k: "Null" };
}
function materializeLazyBuiltin(node2, ctx, scopedRefs) {
  const def = getCallDefs(ctx.cat).get(node2.name);
  if (def?.kind !== "function" || !def.lazy || node2.args.length < 3) return null;
  const varArg = node2.args[1];
  const varName = varArg.k === "Ref" ? varArg.n : varArg.k === "Str" ? varArg.v : null;
  if (!varName) return null;
  const nextScopedRefs = new Set(scopedRefs);
  nextScopedRefs.add(varName);
  const recursedArgs = node2.args.map((a, i) => i === 1 ? a : materializeExprInternal(a, ctx, nextScopedRefs));
  return {
    ...node2,
    args: recursedArgs
  };
}
function materializeExprInternal(node2, ctx, scopedRefs) {
  switch (node2.k) {
    case "Ref":
      return scopedRefs.has(node2.n) ? node2 : resolveRef(node2.n, ctx, "expr");
    case "Ph":
      return node2;
    case "Comp": {
      if (node2.fn && !isRuntimeCall(node2.name, ctx)) {
        pushValidationIssue(ctx, node2.name, "", { code: "unknown-function" });
        return { k: "Null" };
      }
      const lazy2 = materializeLazyBuiltin(node2, ctx, scopedRefs);
      if (lazy2) return lazy2;
      if (isRuntimeCall(node2.name, ctx)) return materializeCall(node2, ctx, (a) => materializeExprInternal(a, ctx, scopedRefs));
      const recursedArgs = node2.args.map((a) => materializeExprInternal(a, ctx, scopedRefs));
      const def = ctx.cat?.get(node2.name);
      if (def) {
        const mappedProps = {};
        for (let i = 0; i < def.params.length && i < recursedArgs.length; i++) mappedProps[def.params[i].name] = recursedArgs[i];
        return {
          ...node2,
          args: recursedArgs,
          mappedProps
        };
      }
      pushValidationIssue(ctx, node2.name, "", {
        code: "unknown-component",
        available: ctx.cat && [...ctx.cat.keys()]
      });
      return {
        ...node2,
        args: recursedArgs
      };
    }
    case "Arr":
      return {
        ...node2,
        els: node2.els.map((e) => materializeExprInternal(e, ctx, scopedRefs))
      };
    case "Obj":
      return {
        ...node2,
        entries: node2.entries.map(([k2, v]) => [k2, materializeExprInternal(v, ctx, scopedRefs)])
      };
    case "BinOp":
      return {
        ...node2,
        left: materializeExprInternal(node2.left, ctx, scopedRefs),
        right: materializeExprInternal(node2.right, ctx, scopedRefs)
      };
    case "UnaryOp":
      return {
        ...node2,
        operand: materializeExprInternal(node2.operand, ctx, scopedRefs)
      };
    case "Ternary":
      return {
        ...node2,
        cond: materializeExprInternal(node2.cond, ctx, scopedRefs),
        then: materializeExprInternal(node2.then, ctx, scopedRefs),
        else: materializeExprInternal(node2.else, ctx, scopedRefs)
      };
    case "Member":
      return {
        ...node2,
        obj: materializeExprInternal(node2.obj, ctx, scopedRefs)
      };
    case "Index":
      return {
        ...node2,
        obj: materializeExprInternal(node2.obj, ctx, scopedRefs),
        index: materializeExprInternal(node2.index, ctx, scopedRefs)
      };
    case "Assign":
      return {
        ...node2,
        value: materializeExprInternal(node2.value, ctx, scopedRefs)
      };
    default:
      return node2;
  }
}
function materializeExpr(node2, ctx) {
  return materializeExprInternal(node2, ctx, /* @__PURE__ */ new Set());
}
function materializeValue(node2, ctx) {
  switch (node2.k) {
    case "Ref":
      return resolveRef(node2.n, ctx, "value");
    case "Str":
      return node2.v;
    case "Num":
      return node2.v;
    case "Bool":
      return node2.v;
    case "Null":
      return null;
    case "Ph":
      return null;
    case "Arr": {
      const items = [];
      for (const e of node2.els) {
        if (e.k === "Ph") continue;
        const value = materializeValue(e, ctx);
        if (value === null && (e.k === "Comp" || e.k === "Ref")) continue;
        items.push(value);
      }
      return items;
    }
    case "Obj": {
      const o = {};
      for (const [k2, v] of node2.entries) o[k2] = materializeValue(v, ctx);
      return o;
    }
    case "Comp": {
      const { name, args } = node2;
      if (node2.fn && !isRuntimeCall(name, ctx)) {
        pushValidationIssue(ctx, name, "", { code: "unknown-function" });
        return null;
      }
      if (isReservedCall(name)) {
        pushValidationIssue(ctx, name, "", { code: "inline-reserved" });
        return null;
      }
      if (isRuntimeCall(name, ctx)) {
        const lazy2 = materializeLazyBuiltin(node2, ctx, /* @__PURE__ */ new Set());
        if (lazy2) return lazy2;
        return materializeCall(node2, ctx, (a) => materializeExpr(a, ctx));
      }
      const def = ctx.cat?.get(name);
      const props = {};
      if (def) {
        let dropComponent = false;
        for (let i = 0; i < def.params.length && i < args.length; i++) {
          const param = def.params[i];
          const value = materializeValue(args[i], ctx);
          props[param.name] = value;
          if (param.schema === void 0) continue;
          let next = validateSchemaValue(value, param.schema, name, `/${param.name}`, ctx);
          if (next === INVALID) {
            next = resolveInvalidValue(param.required, param.defaultValue);
            if (next === INVALID) dropComponent = true;
            else if (next === void 0) delete props[param.name];
          }
          if (next !== INVALID && next !== void 0) props[param.name] = next;
        }
        if (args.length > def.params.length) pushValidationIssue(ctx, name, "", {
          code: "excess-args",
          declared: def.params.length,
          got: args.length
        });
        const missingRequired = def.params.filter((p) => p.required && (!(p.name in props) || props[p.name] === null));
        if (missingRequired.length) {
          const stillInvalid = missingRequired.filter((p) => {
            if (p.defaultValue !== void 0) {
              props[p.name] = p.defaultValue;
              return false;
            }
            return true;
          });
          if (stillInvalid.length) {
            for (const p of stillInvalid) pushValidationIssue(ctx, name, `/${p.name}`, {
              code: p.name in props ? "null-required" : "missing-required",
              signature: buildParamsSignature(name, def.params)
            });
            return null;
          }
        }
        if (dropComponent) return null;
      } else {
        pushValidationIssue(ctx, name, "", {
          code: "unknown-component",
          available: ctx.cat && [...ctx.cat.keys()]
        });
        return null;
      }
      const hasDynamicProps = Object.values(props).some((v) => containsDynamicValue(v));
      return {
        type: "element",
        typeName: name,
        props,
        partial: ctx.partial,
        hasDynamicProps,
        ...node2.componentId ? { componentId: node2.componentId } : {}
      };
    }
    default:
      if (isRuntimeExpr(node2)) return materializeExpr(node2, ctx);
      return node2;
  }
}
function evaluatePropCore(value, context, schemaCtx, reactiveSchema, callbacks) {
  const result = evaluatePropValue$1(value, context, schemaCtx, reactiveSchema, callbacks);
  return isActionPlan(result) ? ownSteps(result) : result;
}
function evaluatePropValue$1(value, context, schemaCtx, reactiveSchema, callbacks) {
  if (value == null) return value;
  if (typeof value !== "object") return value;
  if (isReactiveAssign(value)) return reactiveSchema && isReactiveSchema(reactiveSchema) ? value : context.getState(value.target) ?? null;
  if (isASTNode(value)) {
    if (value.k === "StateRef" && reactiveSchema && isReactiveSchema(reactiveSchema)) return {
      __reactive: "assign",
      target: value.n,
      expr: {
        k: "StateRef",
        n: "$value"
      }
    };
    const result = evaluate(value, context, schemaCtx);
    if (isElementNode(result)) return callbacks.recurseElement(result);
    if (Array.isArray(result)) return result.map((item) => isElementNode(item) ? callbacks.recurseElement(item) : item);
    if (isReactiveAssign(result) && !(reactiveSchema && isReactiveSchema(reactiveSchema))) return context.getState(result.target) ?? null;
    return result;
  }
  if (typeof value === "string" && reactiveSchema && isReactiveSchema(reactiveSchema)) return value;
  if (Array.isArray(value)) return value.map((v) => callbacks.recurse(v, reactiveSchema));
  if (isElementNode(value)) return callbacks.recurseElement(value);
  if (isActionPlan(value)) return value;
  const obj = value;
  let needsEval = false;
  for (const val of Object.values(obj)) if (typeof val === "object" && val !== null) {
    needsEval = true;
    break;
  }
  if (needsEval) {
    const result = {};
    for (const [k2, v] of Object.entries(obj)) result[k2] = callbacks.recurse(v, reactiveSchema);
    return result;
  }
  return value;
}
function isReactiveAssign(value) {
  return typeof value === "object" && value !== null && value.__reactive === "assign";
}
function evaluate(node2, context, schemaCtx) {
  switch (node2.k) {
    case "Str":
      return node2.v;
    case "Num":
      return node2.v;
    case "Bool":
      return node2.v;
    case "Null":
      return null;
    case "Ph":
      return null;
    case "StateRef":
      return context.extraScope?.[node2.n] ?? context.getState(node2.n);
    case "Ref":
    case "RuntimeRef":
      return context.resolveRef(node2.n);
    case "Arr":
      return node2.els.map((el) => evaluate(el, context));
    case "Obj":
      return Object.fromEntries(node2.entries.map(([k2, v]) => [k2, evaluate(v, context)]));
    case "Comp": {
      const builtin = BUILTINS[node2.name];
      if (builtin) {
        if (builtin.lazy) return evaluateLazyBuiltin(node2.name, node2.args, context, schemaCtx);
        return builtin.fn(evaluateArgs(node2, context));
      }
      if (isStep(node2.name)) return evaluateActionCall(node2, context);
      const fns = context.functions;
      if (fns && Object.prototype.hasOwnProperty.call(fns, node2.name)) return callFunction(node2.name, fns[node2.name], node2, context);
      const acts = context.actions;
      if (acts && Object.prototype.hasOwnProperty.call(acts, node2.name)) {
        const def = acts[node2.name];
        const args = callArgs(node2, context, def.params);
        if (missesRequired(args, def.params)) return { steps: [] };
        const params = checkValue(args, def.params, node2.name, "", context, true);
        if (params === INVALID) return { steps: [] };
        const step2 = {
          type: "custom_action",
          name: node2.name,
          params
        };
        customSteps.add(step2);
        return { steps: [step2] };
      }
      if (node2.mappedProps) {
        const def = schemaCtx?.library.components[node2.name];
        const props = {};
        for (const [key, val] of Object.entries(node2.mappedProps)) {
          const propSchema = def?.props?.shape?.[key];
          if (val.k === "StateRef" && propSchema && isReactiveSchema(propSchema)) props[key] = {
            __reactive: "assign",
            target: val.n,
            expr: {
              k: "StateRef",
              n: "$value"
            }
          };
          else if (val.k === "StateRef") props[key] = schemaCtx ? context.getState(val.n) : val;
          else props[key] = evaluate(val, context, schemaCtx);
        }
        const result = {
          type: "element",
          typeName: node2.name,
          props,
          partial: false,
          hasDynamicProps: true,
          ...node2.componentId ? { componentId: node2.componentId } : {}
        };
        if (schemaCtx) {
          for (const [key, val] of Object.entries(props)) if (isElementNode(val)) props[key] = evaluateElementInline(val, context, schemaCtx);
          else if (Array.isArray(val)) props[key] = val.map((item) => isElementNode(item) ? evaluateElementInline(item, context, schemaCtx) : item);
        }
        return result;
      }
      console.warn(`[openui] Unexpected unmapped Comp node: ${node2.name}`);
      return null;
    }
    case "BinOp": {
      if (node2.op === "&&") {
        const left2 = evaluate(node2.left, context);
        return left2 ? evaluate(node2.right, context) : left2;
      }
      if (node2.op === "||") {
        const left2 = evaluate(node2.left, context);
        return left2 ? left2 : evaluate(node2.right, context);
      }
      const left = evaluate(node2.left, context);
      const right = evaluate(node2.right, context);
      switch (node2.op) {
        case "+":
          if (typeof left === "string" || typeof right === "string") return String(left ?? "") + String(right ?? "");
          return toNumber(left) + toNumber(right);
        case "-":
          return toNumber(left) - toNumber(right);
        case "*":
          return toNumber(left) * toNumber(right);
        case "/":
          return toNumber(right) === 0 ? 0 : toNumber(left) / toNumber(right);
        case "%":
          return toNumber(right) === 0 ? 0 : toNumber(left) % toNumber(right);
        case "==":
          return left == right;
        case "!=":
          return left != right;
        case ">":
          return toNumber(left) > toNumber(right);
        case "<":
          return toNumber(left) < toNumber(right);
        case ">=":
          return toNumber(left) >= toNumber(right);
        case "<=":
          return toNumber(left) <= toNumber(right);
        default:
          return null;
      }
    }
    case "UnaryOp":
      if (node2.op === "!") return !evaluate(node2.operand, context);
      if (node2.op === "-") return -toNumber(evaluate(node2.operand, context));
      return null;
    case "Ternary":
      return evaluate(node2.cond, context) ? evaluate(node2.then, context) : evaluate(node2.else, context);
    case "Member": {
      const obj = evaluate(node2.obj, context);
      if (obj == null) return null;
      if (Array.isArray(obj)) {
        if (node2.field === "length") return obj.length;
        return obj.map((item) => item?.[node2.field] ?? null);
      }
      return obj[node2.field];
    }
    case "Index": {
      const obj = evaluate(node2.obj, context);
      const idx = evaluate(node2.index, context);
      if (obj == null || idx == null) return null;
      if (Array.isArray(obj)) return obj[toNumber(idx)];
      return obj[String(idx)];
    }
    case "Assign":
      return {
        __reactive: "assign",
        target: node2.target,
        expr: node2.value
      };
  }
}
function evaluateElementInline(el, context, schemaCtx) {
  if (el.hasDynamicProps === false) return el;
  const def = schemaCtx.library.components[el.typeName];
  const evaluated = {};
  for (const [key, value] of Object.entries(el.props)) {
    const propSchema = def?.props?.shape?.[key];
    evaluated[key] = evaluatePropInline(value, context, schemaCtx, propSchema);
  }
  return {
    ...el,
    props: evaluated
  };
}
function evaluatePropInline(value, context, schemaCtx, reactiveSchema) {
  return evaluatePropCore(value, context, schemaCtx, reactiveSchema, {
    recurseElement: (el) => evaluateElementInline(el, context, schemaCtx),
    recurse: (v, rs) => evaluatePropInline(v, context, schemaCtx, rs)
  });
}
function evaluateArgs(node2, context, params = BUILTIN_CALLS.get(node2.name)?.params ?? []) {
  const named2 = node2.mappedProps ?? nameArgs(node2.args, params);
  const args = {};
  for (const key in named2) args[key] = evaluate(named2[key], context);
  return args;
}
function callArgs(node2, context, params) {
  const args = evaluateArgs(node2, context, Object.keys(params.properties ?? {}).map((name) => ({
    name,
    required: false
  })));
  for (const key in args) if (args[key] === null && !params.required?.includes(key)) delete args[key];
  return args;
}
function checkValue(value, schema, name, path, context, strict = false) {
  const ctx = {
    errors: [],
    partial: false
  };
  const checked = validateSchemaValue(value, schema, name, path, ctx);
  for (const e of ctx.errors) context.reportError?.(`@${name}: ${e.message}`);
  return strict && ctx.errors.length > 0 ? INVALID : checked;
}
function missesRequired(args, params) {
  return !!params.required?.some((key) => args[key] == null && getSchemaDefaultValue(params.properties?.[key]) === void 0);
}
function callFunction(name, def, node2, context) {
  const raw = callArgs(node2, context, def.params);
  if (missesRequired(raw, def.params)) return null;
  const args = checkValue(raw, def.params, name, "", context);
  if (args === INVALID) return null;
  let result;
  try {
    result = def.fn(args);
  } catch (e) {
    context.reportError?.(`@${name} threw: ${e instanceof Error ? e.message : String(e)}`);
    return null;
  }
  if (!def.returns) return result;
  const checked = checkValue(result, def.returns, name, "/returns", context);
  return checked === INVALID ? null : checked ?? null;
}
function isActionPlan(value) {
  return typeof value === "object" && value !== null && Array.isArray(value.steps);
}
function flattenPlans(values) {
  return ownSteps({ steps: values.flatMap((v) => {
    if (isActionPlan(v)) return v.steps;
    return v != null && typeof v === "object" && "type" in v ? [v] : [];
  }) });
}
var customSteps = /* @__PURE__ */ new WeakSet();
function ownSteps(plan) {
  const own = (s) => s?.type !== "custom_action" || customSteps.has(s);
  return plan.steps.every(own) ? plan : {
    ...plan,
    steps: plan.steps.filter(own)
  };
}
function evaluateActionCall(node2, context) {
  const { name, args } = node2;
  if (name === "Action") {
    const list = args.length > 0 ? evaluate(args[0], context) : [];
    return flattenPlans(Array.isArray(list) ? list : []);
  }
  const def = BUILTIN_STEPS[name];
  const step2 = def.step ? def.step(evaluateArgs(node2, context)) : evaluateLazyStep(name, args);
  return { steps: step2 ? [step2] : [] };
}
function evaluateLazyStep(name, args) {
  switch (name) {
    case "Run": {
      const refNode = args[0];
      if (refNode?.k !== "RuntimeRef") return null;
      return {
        type: ACTION_STEPS.Run,
        statementId: refNode.n,
        refType: refNode.refType
      };
    }
    case "Set":
      if (args.length < 2 || args[0].k !== "StateRef") return null;
      return {
        type: ACTION_STEPS.Set,
        target: args[0].n,
        valueAST: args[1]
      };
    case "Reset": {
      const targets = args.filter((a) => a.k === "StateRef").map((a) => a.n);
      if (targets.length === 0) return null;
      return {
        type: ACTION_STEPS.Reset,
        targets
      };
    }
    default:
      return null;
  }
}
function substituteRef(node2, varName, value) {
  switch (node2.k) {
    case "Ref":
      return node2.n === varName ? toLiteralAST(value) : node2;
    case "Member":
      if (isASTNode(node2.obj)) {
        const subObj = substituteRef(node2.obj, varName, value);
        if (subObj.k === "Obj") {
          const entry = subObj.entries.find(([k2]) => k2 === node2.field);
          if (entry) return entry[1];
        }
        return {
          ...node2,
          obj: subObj
        };
      }
      return node2;
    case "Index":
      return {
        ...node2,
        obj: isASTNode(node2.obj) ? substituteRef(node2.obj, varName, value) : node2.obj,
        index: isASTNode(node2.index) ? substituteRef(node2.index, varName, value) : node2.index
      };
    case "BinOp":
      return {
        ...node2,
        left: substituteRef(node2.left, varName, value),
        right: substituteRef(node2.right, varName, value)
      };
    case "UnaryOp":
      return {
        ...node2,
        operand: substituteRef(node2.operand, varName, value)
      };
    case "Ternary":
      return {
        ...node2,
        cond: substituteRef(node2.cond, varName, value),
        then: substituteRef(node2.then, varName, value),
        else: substituteRef(node2.else, varName, value)
      };
    case "Arr":
      return {
        ...node2,
        els: node2.els.map((e) => substituteRef(e, varName, value))
      };
    case "Obj":
      return {
        ...node2,
        entries: node2.entries.map(([k2, v]) => [k2, substituteRef(v, varName, value)])
      };
    case "Comp": {
      const sub = (a) => substituteRef(a, varName, value);
      const result = {
        ...node2,
        args: node2.args.map(sub)
      };
      if (node2.mappedProps) result.mappedProps = mapValues(node2.mappedProps, sub);
      return result;
    }
    case "Assign":
      return {
        ...node2,
        value: substituteRef(node2.value, varName, value)
      };
    default:
      return node2;
  }
}
function mapValues(record, fn) {
  const out = {};
  for (const key in record) out[key] = fn(record[key]);
  return out;
}
function evaluateLazyBuiltin(name, args, context, schemaCtx) {
  if (name === "Each") {
    if (args.length < 3) return [];
    const arr = evaluate(args[0], context);
    if (!Array.isArray(arr)) return [];
    const varName = args[1].k === "Ref" ? args[1].n : args[1].k === "Str" ? args[1].v : null;
    if (!varName) return [];
    const template = args[2];
    return arr.map((item, _idx) => {
      const substituted = substituteRef(template, varName, item);
      const childCtx = {
        ...context,
        resolveRef: (refName2) => {
          if (refName2 === varName) return item;
          return context.resolveRef(refName2);
        }
      };
      const result = evaluate(substituted, childCtx, schemaCtx);
      if (schemaCtx && isElementNode(result)) return evaluateElementInline(result, childCtx, schemaCtx);
      return result;
    });
  }
  return null;
}
var PREC_TERNARY = 1;
var PREC_OR = 2;
var PREC_AND = 3;
var PREC_EQ = 4;
var PREC_CMP = 5;
var PREC_ADD = 6;
var PREC_MUL = 7;
var PREC_UNARY = 8;
var PREC_MEMBER = 9;
function parseExpression(tokens) {
  let pos = 0;
  const cur = () => tokens[pos] ?? { t: 13 };
  const adv = () => {
    const tok = cur();
    pos++;
    return tok;
  };
  const eat = (kind) => {
    if (cur().t === kind) pos++;
  };
  function getInfixPrec(tok) {
    switch (tok.t) {
      case 34:
        return PREC_TERNARY;
      case 32:
        return PREC_OR;
      case 31:
        return PREC_AND;
      case 25:
      case 26:
        return PREC_EQ;
      case 27:
      case 28:
      case 29:
      case 30:
        return PREC_CMP;
      case 20:
      case 21:
        return PREC_ADD;
      case 22:
      case 23:
      case 24:
        return PREC_MUL;
      case 19:
      case 3:
        return PREC_MEMBER;
      default:
        return 0;
    }
  }
  function parseExpr(minPrec = 0) {
    let left = parsePrefix();
    while (getInfixPrec(cur()) > minPrec) left = parseInfix(left);
    return left;
  }
  function parsePrefix() {
    const tok = cur();
    if (tok.t === 14) {
      adv();
      return {
        k: "Str",
        v: tok.v
      };
    }
    if (tok.t === 15) {
      adv();
      return {
        k: "Num",
        v: tok.v
      };
    }
    if (tok.t === 10) {
      adv();
      return {
        k: "Bool",
        v: true
      };
    }
    if (tok.t === 11) {
      adv();
      return {
        k: "Bool",
        v: false
      };
    }
    if (tok.t === 12) {
      adv();
      return { k: "Null" };
    }
    if (tok.t === 3) return parseArr();
    if (tok.t === 5) return parseObj();
    if (tok.t === 18) {
      const name = tok.v;
      adv();
      if (cur().t === 9) {
        adv();
        return {
          k: "Assign",
          target: name,
          value: parseExpr(0)
        };
      }
      return {
        k: "StateRef",
        n: name
      };
    }
    if (tok.t === 17) {
      const name = tok.v;
      if (tokens[pos + 1]?.t === 1 && (!isBuiltin(name) || name === "Action")) return parseComp();
      adv();
      return {
        k: "Ref",
        n: name
      };
    }
    if (tok.t === 35) {
      if (tokens[pos + 1]?.t === 1) {
        const call = parseComp();
        if (call.k === "Comp" && !isBuiltin(call.name)) call.fn = true;
        return call;
      }
      adv();
      return {
        k: "Ref",
        n: tok.v
      };
    }
    if (tok.t === 16) {
      adv();
      return {
        k: "Ref",
        n: tok.v
      };
    }
    if (tok.t === 33) {
      adv();
      return {
        k: "UnaryOp",
        op: "!",
        operand: parseExpr(PREC_UNARY)
      };
    }
    if (tok.t === 21) {
      adv();
      return {
        k: "UnaryOp",
        op: "-",
        operand: parseExpr(PREC_UNARY)
      };
    }
    if (tok.t === 1) {
      adv();
      const inner = parseExpr(0);
      eat(2);
      return inner;
    }
    adv();
    return { k: "Null" };
  }
  function parseInfix(left) {
    const tok = cur();
    if (tok.t === 20) {
      adv();
      return {
        k: "BinOp",
        op: "+",
        left,
        right: parseExpr(PREC_ADD)
      };
    }
    if (tok.t === 21) {
      adv();
      return {
        k: "BinOp",
        op: "-",
        left,
        right: parseExpr(PREC_ADD)
      };
    }
    if (tok.t === 22) {
      adv();
      return {
        k: "BinOp",
        op: "*",
        left,
        right: parseExpr(PREC_MUL)
      };
    }
    if (tok.t === 23) {
      adv();
      return {
        k: "BinOp",
        op: "/",
        left,
        right: parseExpr(PREC_MUL)
      };
    }
    if (tok.t === 24) {
      adv();
      return {
        k: "BinOp",
        op: "%",
        left,
        right: parseExpr(PREC_MUL)
      };
    }
    if (tok.t === 25) {
      adv();
      return {
        k: "BinOp",
        op: "==",
        left,
        right: parseExpr(PREC_EQ)
      };
    }
    if (tok.t === 26) {
      adv();
      return {
        k: "BinOp",
        op: "!=",
        left,
        right: parseExpr(PREC_EQ)
      };
    }
    if (tok.t === 27) {
      adv();
      return {
        k: "BinOp",
        op: ">",
        left,
        right: parseExpr(PREC_CMP)
      };
    }
    if (tok.t === 28) {
      adv();
      return {
        k: "BinOp",
        op: "<",
        left,
        right: parseExpr(PREC_CMP)
      };
    }
    if (tok.t === 29) {
      adv();
      return {
        k: "BinOp",
        op: ">=",
        left,
        right: parseExpr(PREC_CMP)
      };
    }
    if (tok.t === 30) {
      adv();
      return {
        k: "BinOp",
        op: "<=",
        left,
        right: parseExpr(PREC_CMP)
      };
    }
    if (tok.t === 31) {
      adv();
      return {
        k: "BinOp",
        op: "&&",
        left,
        right: parseExpr(PREC_AND)
      };
    }
    if (tok.t === 32) {
      adv();
      return {
        k: "BinOp",
        op: "||",
        left,
        right: parseExpr(PREC_OR)
      };
    }
    if (tok.t === 34) {
      adv();
      const then = parseExpr(0);
      eat(8);
      return {
        k: "Ternary",
        cond: left,
        then,
        else: parseExpr(0)
      };
    }
    if (tok.t === 19) {
      adv();
      const fieldTok = cur();
      return {
        k: "Member",
        obj: left,
        field: fieldTok.t === 16 || fieldTok.t === 17 || fieldTok.t === 14 || fieldTok.t === 15 ? (adv(), String(fieldTok.v)) : fieldTok.t === 18 ? (adv(), fieldTok.v.replace(/^\$/, "")) : (adv(), "?")
      };
    }
    if (tok.t === 3) {
      adv();
      const index = parseExpr(0);
      eat(4);
      return {
        k: "Index",
        obj: left,
        index
      };
    }
    return left;
  }
  function parseComp() {
    const name = cur().v;
    adv();
    eat(1);
    const args = [];
    while (cur().t !== 2 && cur().t !== 13) {
      args.push(parseExpr(0));
      if (cur().t === 7) adv();
    }
    eat(2);
    return {
      k: "Comp",
      name,
      args
    };
  }
  function parseArr() {
    adv();
    const els = [];
    while (cur().t !== 4 && cur().t !== 13) {
      els.push(parseExpr(0));
      if (cur().t === 7) adv();
    }
    eat(4);
    return {
      k: "Arr",
      els
    };
  }
  function parseObj() {
    adv();
    const entries = [];
    while (cur().t !== 6 && cur().t !== 13) {
      const kt = cur();
      const key = kt.t === 16 || kt.t === 14 || kt.t === 17 || kt.t === 15 ? (adv(), String(kt.v)) : kt.t === 18 ? (adv(), kt.v.replace(/^\$/, "")) : (adv(), "?");
      eat(8);
      entries.push([key, parseExpr(0)]);
      if (cur().t === 7) adv();
    }
    eat(6);
    return {
      k: "Obj",
      entries
    };
  }
  return parseExpr(0);
}
function tokenize(src) {
  const tokens = [];
  let i = 0;
  const n = src.length;
  while (i < n) {
    while (i < n && (src[i] === " " || src[i] === "	" || src[i] === "\r")) i++;
    if (i >= n) break;
    const c = src[i];
    if (c === "\n") {
      tokens.push({
        t: 0,
        start: i
      });
      i++;
      continue;
    }
    if (c === "(") {
      tokens.push({ t: 1 });
      i++;
      continue;
    }
    if (c === ")") {
      tokens.push({ t: 2 });
      i++;
      continue;
    }
    if (c === "[") {
      tokens.push({ t: 3 });
      i++;
      continue;
    }
    if (c === "]") {
      tokens.push({ t: 4 });
      i++;
      continue;
    }
    if (c === "{") {
      tokens.push({ t: 5 });
      i++;
      continue;
    }
    if (c === "}") {
      tokens.push({ t: 6 });
      i++;
      continue;
    }
    if (c === ",") {
      tokens.push({ t: 7 });
      i++;
      continue;
    }
    if (c === ":") {
      tokens.push({ t: 8 });
      i++;
      continue;
    }
    if (c === "=") {
      if (i + 1 < n && src[i + 1] === "=") {
        tokens.push({ t: 25 });
        i += 2;
      } else {
        tokens.push({ t: 9 });
        i++;
      }
      continue;
    }
    if (c === "!") {
      if (i + 1 < n && src[i + 1] === "=") {
        tokens.push({ t: 26 });
        i += 2;
      } else {
        tokens.push({ t: 33 });
        i++;
      }
      continue;
    }
    if (c === ">") {
      if (i + 1 < n && src[i + 1] === "=") {
        tokens.push({ t: 29 });
        i += 2;
      } else {
        tokens.push({ t: 27 });
        i++;
      }
      continue;
    }
    if (c === "<") {
      if (i + 1 < n && src[i + 1] === "=") {
        tokens.push({ t: 30 });
        i += 2;
      } else {
        tokens.push({ t: 28 });
        i++;
      }
      continue;
    }
    if (c === "&") {
      if (i + 1 < n && src[i + 1] === "&") {
        tokens.push({ t: 31 });
        i += 2;
      } else {
        tokens.push({ t: 31 });
        i++;
      }
      continue;
    }
    if (c === "|") {
      if (i + 1 < n && src[i + 1] === "|") {
        tokens.push({ t: 32 });
        i += 2;
      } else {
        tokens.push({ t: 32 });
        i++;
      }
      continue;
    }
    if (c === ".") {
      tokens.push({ t: 19 });
      i++;
      continue;
    }
    if (c === "?") {
      tokens.push({ t: 34 });
      i++;
      continue;
    }
    if (c === "+") {
      tokens.push({ t: 20 });
      i++;
      continue;
    }
    if (c === "*") {
      tokens.push({ t: 22 });
      i++;
      continue;
    }
    if (c === "#" || c === "/" && src[i + 1] === "/") {
      while (i < n && src[i] !== "\n") i++;
      continue;
    }
    if (c === "/") {
      tokens.push({ t: 23 });
      i++;
      continue;
    }
    if (c === "%") {
      tokens.push({ t: 24 });
      i++;
      continue;
    }
    if (c === '"') {
      const start = i;
      i++;
      let isClosed = false;
      while (i < n) if (src[i] === "\\") i += 2;
      else if (src[i] === '"') {
        i++;
        isClosed = true;
        break;
      } else i++;
      const rawString = src.slice(start, i);
      try {
        const validJsonString = isClosed ? rawString : rawString + '"';
        tokens.push({
          t: 14,
          v: JSON.parse(validJsonString)
        });
      } catch {
        const stripped = rawString.replace(/^"|"$/g, "");
        tokens.push({
          t: 14,
          v: stripped
        });
      }
      continue;
    }
    if (c === "'") {
      i++;
      let result = "";
      while (i < n) if (src[i] === "\\") {
        i++;
        if (i < n) {
          const esc = src[i];
          if (esc === "'") result += "'";
          else if (esc === "\\") result += "\\";
          else if (esc === "n") result += "\n";
          else if (esc === "t") result += "	";
          else result += esc;
          i++;
        }
      } else if (src[i] === "'") {
        i++;
        break;
      } else {
        result += src[i];
        i++;
      }
      tokens.push({
        t: 14,
        v: result
      });
      continue;
    }
    if (c === "-") {
      const prev = tokens.length > 0 ? tokens[tokens.length - 1] : null;
      if (!(prev != null && (prev.t === 15 || prev.t === 14 || prev.t === 16 || prev.t === 17 || prev.t === 2 || prev.t === 4 || prev.t === 10 || prev.t === 11 || prev.t === 12 || prev.t === 18 || prev.t === 35)) && i + 1 < n && src[i + 1] >= "0" && src[i + 1] <= "9") {
      } else {
        tokens.push({ t: 21 });
        i++;
        continue;
      }
    }
    const isDigit = c >= "0" && c <= "9";
    const isNegDigit = c === "-" && i + 1 < n && src[i + 1] >= "0" && src[i + 1] <= "9";
    if (isDigit || isNegDigit) {
      const start = i;
      if (src[i] === "-") i++;
      while (i < n && src[i] >= "0" && src[i] <= "9") i++;
      if (i < n && src[i] === "." && i + 1 < n && src[i + 1] >= "0" && src[i + 1] <= "9") {
        i++;
        while (i < n && src[i] >= "0" && src[i] <= "9") i++;
      }
      if (i < n && (src[i] === "e" || src[i] === "E")) {
        i++;
        if (i < n && (src[i] === "+" || src[i] === "-")) i++;
        while (i < n && src[i] >= "0" && src[i] <= "9") i++;
      }
      tokens.push({
        t: 15,
        v: +src.slice(start, i)
      });
      continue;
    }
    if (c === "$" && i + 1 < n && (src[i + 1] >= "a" && src[i + 1] <= "z" || src[i + 1] >= "A" && src[i + 1] <= "Z" || src[i + 1] === "_")) {
      const start = i;
      i++;
      while (i < n && (src[i] >= "a" && src[i] <= "z" || src[i] >= "A" && src[i] <= "Z" || src[i] >= "0" && src[i] <= "9" || src[i] === "_")) i++;
      tokens.push({
        t: 18,
        v: src.slice(start, i),
        start
      });
      continue;
    }
    if (c >= "a" && c <= "z" || c >= "A" && c <= "Z" || c === "_") {
      const start = i;
      while (i < n && (src[i] >= "a" && src[i] <= "z" || src[i] >= "A" && src[i] <= "Z" || src[i] >= "0" && src[i] <= "9" || src[i] === "_")) i++;
      const word = src.slice(start, i);
      if (word === "true") {
        tokens.push({ t: 10 });
        continue;
      }
      if (word === "false") {
        tokens.push({ t: 11 });
        continue;
      }
      if (word === "null") {
        tokens.push({ t: 12 });
        continue;
      }
      const kind = c >= "A" && c <= "Z" ? 17 : 16;
      tokens.push({
        t: kind,
        v: word,
        start
      });
      continue;
    }
    if (c === "@" && i + 1 < n && (src[i + 1] >= "a" && src[i + 1] <= "z" || src[i + 1] >= "A" && src[i + 1] <= "Z" || src[i + 1] === "_")) {
      i++;
      const start = i;
      while (i < n && (src[i] >= "a" && src[i] <= "z" || src[i] >= "A" && src[i] <= "Z" || src[i] >= "0" && src[i] <= "9" || src[i] === "_")) i++;
      tokens.push({
        t: 35,
        v: src.slice(start, i)
      });
      continue;
    }
    i++;
  }
  tokens.push({
    t: 13,
    start: n
  });
  return tokens;
}
function autoClose(input) {
  const stack = [];
  let inStr = false;
  let esc = false;
  for (let i = 0; i < input.length; i++) {
    const c = input[i];
    if (esc) {
      esc = false;
      continue;
    }
    if (c === "\\" && inStr) {
      esc = true;
      continue;
    }
    if (inStr) {
      if (c === inStr) inStr = false;
      continue;
    }
    if (c === '"' || c === "'") {
      inStr = c;
      continue;
    }
    if (c === "(" || c === "[" || c === "{") stack.push(c);
    else if (c === ")" && stack[stack.length - 1] === "(") stack.pop();
    else if (c === "]" && stack[stack.length - 1] === "[") stack.pop();
    else if (c === "}" && stack[stack.length - 1] === "{") stack.pop();
  }
  if (!(!!inStr || stack.length > 0)) return {
    text: input,
    wasIncomplete: false
  };
  let out = input;
  if (inStr) {
    if (esc) out += "\\";
    out += inStr;
  }
  for (let j = stack.length - 1; j >= 0; j--) out += stack[j] === "(" ? ")" : stack[j] === "[" ? "]" : "}";
  return {
    text: out,
    wasIncomplete: true
  };
}
function split(tokens) {
  const stmts = [];
  let pos = 0;
  while (pos < tokens.length) {
    while (pos < tokens.length && tokens[pos].t === 0) pos++;
    if (pos >= tokens.length || tokens[pos].t === 13) break;
    const tok = tokens[pos];
    if (tok.t !== 16 && tok.t !== 17 && tok.t !== 18) {
      while (pos < tokens.length && tokens[pos].t !== 0 && tokens[pos].t !== 13) pos++;
      continue;
    }
    const id = tok.v;
    const idTokenType = tok.t;
    pos++;
    if (pos >= tokens.length || tokens[pos].t !== 9) {
      while (pos < tokens.length && tokens[pos].t !== 0 && tokens[pos].t !== 13) pos++;
      continue;
    }
    pos++;
    const expr = [];
    let depth = 0;
    let ternaryDepth = 0;
    while (pos < tokens.length && tokens[pos].t !== 13) {
      const tt = tokens[pos].t;
      if (tt === 0 && depth <= 0 && ternaryDepth <= 0) {
        let peek = pos + 1;
        while (peek < tokens.length && tokens[peek].t === 0) peek++;
        const nextT = peek < tokens.length ? tokens[peek].t : 13;
        if (nextT === 34 || nextT === 8 && ternaryDepth > 0) {
          pos++;
          continue;
        }
        break;
      }
      if (tt === 0) {
        pos++;
        continue;
      }
      if (tt === 1 || tt === 3 || tt === 5) depth++;
      else if ((tt === 2 || tt === 4 || tt === 6) && depth > 0) depth--;
      else if (tt === 34 && depth === 0) ternaryDepth++;
      else if (tt === 8 && depth === 0 && ternaryDepth > 0) ternaryDepth--;
      expr.push(tokens[pos++]);
    }
    if (expr.length) stmts.push({
      id,
      idTokenType,
      tokens: expr,
      start: tok.start,
      end: tokens[pos]?.start
    });
  }
  return stmts;
}
function emptyResult(incomplete = true) {
  return {
    root: null,
    meta: {
      incomplete,
      unresolved: [],
      orphaned: [],
      statementCount: 0,
      errors: []
    },
    stateDeclarations: {},
    queryStatements: [],
    mutationStatements: []
  };
}
function collectQueryDeps(node2) {
  if (!isASTNode(node2)) return [];
  const refs = /* @__PURE__ */ new Set();
  walkAST(node2, (current) => {
    if (current.k === "StateRef") refs.add(current.n);
  });
  return [...refs];
}
function collectQueryReads(nodes) {
  const reads = /* @__PURE__ */ new Set();
  for (const node2 of nodes) {
    if (!node2) continue;
    walkAST(node2, (current) => {
      if (current.k === "RuntimeRef" && current.refType === "query") reads.add(current.n);
    });
  }
  return [...reads];
}
function findQueryCycles(queries) {
  const order = new Map(queries.map((q, i) => [q.statementId, i]));
  const reads = new Map(queries.map((q) => [q.statementId, q.waitFor ?? []]));
  const done = /* @__PURE__ */ new Set();
  const path = [];
  const cycles = [];
  const visit = (id) => {
    path.push(id);
    for (const dep of reads.get(id)) {
      const at = path.indexOf(dep);
      if (at >= 0) cycles.push(path.slice(at).sort((a, b) => order.get(a) - order.get(b)));
      else if (reads.has(dep) && !done.has(dep)) visit(dep);
    }
    path.pop();
    done.add(id);
  };
  for (const q of queries) if (!done.has(q.statementId)) visit(q.statementId);
  return cycles;
}
function stateDefault(value, declared) {
  if (isASTNode(value)) return onlyBuiltinFunctions(value) ? evaluate(value, {
    getState: (name) => declared[name] ?? null,
    resolveRef: () => null
  }) : null;
  if (Array.isArray(value)) return value.map((item) => stateDefault(item, declared));
  if (value && typeof value === "object" && !isElementNode(value)) return Object.fromEntries(Object.entries(value).map(([k2, v]) => [k2, stateDefault(v, declared)]));
  return value;
}
function onlyBuiltinFunctions(node2) {
  let ok = true;
  walkAST(node2, (current) => {
    if (current.k === "Comp" && BUILTIN_CALLS.get(current.name)?.kind !== "function") ok = false;
  });
  return ok;
}
function classifyStatement(raw, expr) {
  if (expr.k === "Comp" && expr.name === RESERVED_CALLS.Query) return {
    kind: "query",
    id: raw.id,
    call: {
      callee: RESERVED_CALLS.Query,
      args: expr.args
    },
    expr
  };
  if (expr.k === "Comp" && expr.name === RESERVED_CALLS.Mutation) return {
    kind: "mutation",
    id: raw.id,
    call: {
      callee: RESERVED_CALLS.Mutation,
      args: expr.args
    },
    expr
  };
  if (raw.idTokenType === 18) return {
    kind: "state",
    id: raw.id,
    init: expr
  };
  return {
    kind: "value",
    id: raw.id,
    expr
  };
}
function extractStatements(stmts, ctx, partialRef) {
  const stateDeclarations = {};
  const queryStatements = [];
  const mutationStatements = [];
  for (const stmt of stmts) switch (stmt.kind) {
    case "state":
      stateDeclarations[stmt.id] = stateDefault(materializeValue(stmt.init, ctx), stateDeclarations);
      break;
    case "query": {
      const args = withStatement(ctx, stmt.id, () => stmt.call.args.map((arg) => materializeExpr(arg, ctx)));
      const deps = collectQueryDeps(args[1]);
      const waitFor = collectQueryReads([args[0], args[1]]);
      queryStatements.push({
        statementId: stmt.id,
        toolAST: args[0] ?? null,
        argsAST: args[1] ?? null,
        defaultsAST: args[2] ?? null,
        refreshAST: args[3] ?? null,
        deps: deps.length > 0 ? deps : void 0,
        waitFor: waitFor.length > 0 ? waitFor : void 0,
        complete: true
      });
      break;
    }
    case "mutation": {
      const args = withStatement(ctx, stmt.id, () => stmt.call.args.map((arg) => materializeExpr(arg, ctx)));
      mutationStatements.push({
        statementId: stmt.id,
        toolAST: args[0] ?? null,
        argsAST: args[1] ?? null
      });
      break;
    }
  }
  for (const cycle of findQueryCycles(queryStatements)) withStatement(ctx, cycle[0], () => pushValidationIssue(ctx, "Query", "", {
    code: "query-cycle",
    cycle
  }));
  for (const stmt of stmts) {
    const nodes = stmt.kind === "state" ? [stmt.init] : stmt.kind === "value" ? [stmt.expr] : stmt.kind === "query" || stmt.kind === "mutation" ? stmt.call.args : [];
    for (const node2 of nodes) for (const dep of collectQueryDeps(node2)) {
      if (dep === partialRef?.name && partialRef.stmts.has(stmt)) continue;
      if (!(dep in stateDeclarations)) stateDeclarations[dep] = null;
    }
  }
  return {
    stateDeclarations,
    queryStatements,
    mutationStatements
  };
}
var DEFAULT_ROOT_STATEMENT_ID = "root";
function isComponentCall(node2) {
  return node2?.k === "Comp" && !node2.fn && !isBuiltin(node2.name) && !isReservedCall(node2.name);
}
function pickEntry(stmtMap, rootName) {
  if (stmtMap.has(DEFAULT_ROOT_STATEMENT_ID)) return {
    id: DEFAULT_ROOT_STATEMENT_ID,
    fallback: false
  };
  for (const stmt of stmtMap.values()) if (stmt.kind === "value" && isComponentCall(stmt.expr) && stmt.expr.name === rootName) return {
    id: stmt.id,
    fallback: true
  };
  return null;
}
function resolvesToComponentCall(node2, syms) {
  const seen = /* @__PURE__ */ new Set();
  while (node2?.k === "Ref" && !seen.has(node2.n)) {
    seen.add(node2.n);
    node2 = syms.get(node2.n);
  }
  return isComponentCall(node2);
}
function containsComponent(node2) {
  let found2 = false;
  walkAST(node2, (current) => {
    if (isComponentCall(current)) found2 = true;
  });
  return found2;
}
var stampedStatements = /* @__PURE__ */ new WeakSet();
var parsedStatements = /* @__PURE__ */ new WeakMap();
function buildResult(stmtMap, typedStmts, wasIncomplete, stmtCount, cat, rootName, partialRef) {
  const entry = pickEntry(stmtMap, rootName);
  const syms = /* @__PURE__ */ new Map();
  for (const [id, stmt] of stmtMap) {
    const expr = stmt.kind === "state" ? stmt.init : stmt.expr;
    syms.set(id, expr);
    if (!stampedStatements.has(expr)) {
      stampedStatements.add(expr);
      let n = 0;
      walkAST(expr, (node2) => {
        if (isComponentCall(node2)) node2.componentId = node2 === expr ? id : `${id}.${n++}`;
      });
    }
  }
  const unres = [];
  const errors = [];
  const unreached = /* @__PURE__ */ new Set();
  for (const [id, stmt] of stmtMap) {
    if (id === entry?.id) continue;
    if (stmt.kind === "state" || stmt.kind === "query" || stmt.kind === "mutation") continue;
    unreached.add(id);
  }
  const ctx = {
    syms,
    cat,
    errors,
    unres,
    visited: /* @__PURE__ */ new Set(),
    partial: wasIncomplete,
    currentStatementId: entry?.id,
    unreached
  };
  let root = null;
  let rootExpression;
  if (entry) {
    const materialized = materializeValue(syms.get(entry.id), ctx);
    if (isElementNode(materialized)) root = withStatementId(materialized, entry.id);
    else if (isASTNode(materialized) && containsComponent(materialized)) rootExpression = materialized;
  }
  const { stateDeclarations, queryStatements, mutationStatements } = extractStatements(typedStmts, ctx, partialRef);
  ctx.currentStatementId = entry?.id;
  const component = rootName ?? "";
  if (!entry) pushValidationIssue(ctx, component, "", {
    code: "no-root",
    reason: "missing"
  });
  else if (!root && !rootExpression && !resolvesToComponentCall(syms.get(entry.id), syms)) pushValidationIssue(ctx, component, "", {
    code: "no-root",
    reason: "not-component"
  });
  else if (entry.fallback) pushValidationIssue(ctx, component, "", {
    code: "no-root",
    reason: root ? "fallback" : "missing"
  });
  const orphaned = entry ? [...unreached] : [];
  const result = {
    root,
    ...rootExpression ? { rootExpression } : {},
    meta: {
      incomplete: wasIncomplete,
      unresolved: unres,
      orphaned,
      statementCount: stmtCount,
      errors
    },
    stateDeclarations,
    queryStatements,
    mutationStatements
  };
  parsedStatements.set(result, {
    statements: syms,
    cat
  });
  return result;
}
var STATEMENT_START = /^\s*\$?[A-Za-z_]\w*\s*=(?!=)/;
var FENCE_LINE = /^[ \t]*```[ \t]*([\w.+-]*)[ \t]*(.*?)[ \t]*\r?$/;
function openerCode(tag, rest) {
  if (STATEMENT_START.test(rest)) return rest;
  if (tag && /^=(?!=)/.test(rest)) return tag + " " + rest;
  return null;
}
function scanCode(line, state) {
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (state.open) {
      if (c === "\\") i++;
      else if (c === '"') state.open = false;
    } else if (c === '"') state.open = true;
    else if (c === "(" || c === "[" || c === "{") state.depth++;
    else if ((c === ")" || c === "]" || c === "}") && state.depth > 0) state.depth--;
  }
}
function startsProgram(block) {
  return STATEMENT_START.test(block.replace(/^(\s*(\/\/|#)[^\n]*\n)+/, ""));
}
function stripFences(input) {
  if (!input.includes("```")) return input;
  const blocks = [];
  const outside = [];
  let body = null;
  let script = false;
  const scan = {
    open: false,
    depth: 0
  };
  for (const line of input.split("\n")) {
    const fence = scan.open ? null : FENCE_LINE.exec(line);
    if (!fence) {
      if (script) continue;
      (body ?? outside).push(line);
      if (scan.open || scan.depth > 0 || body !== null || STATEMENT_START.test(line)) scanCode(line, scan);
      continue;
    }
    scan.depth = 0;
    const [, tag = "", rest = ""] = fence;
    if (body !== null) {
      if (!script) blocks.push(body.join("\n"));
      body = null;
      script = false;
      continue;
    }
    if (rest.includes("```")) continue;
    const code = openerCode(tag, rest);
    script = tag.toLowerCase() === "openui-js";
    body = code === null ? [] : [code];
  }
  if (body !== null && !script) blocks.push(body.join("\n"));
  if (blocks.some(startsProgram)) return blocks.join("\n");
  return outside.some((l) => STATEMENT_START.test(l)) || blocks.every((b) => b.trim() === "") ? outside.join("\n") : blocks.join("\n");
}
function stripComments(input) {
  let inStr = false;
  return input.split("\n").map((line) => {
    for (let i = 0; i < line.length; i++) {
      const c = line[i];
      if (inStr) {
        if (c === "\\" && i + 1 < line.length) {
          i++;
          continue;
        }
        if (c === inStr) inStr = false;
        continue;
      }
      if (c === '"' || c === "'") {
        inStr = c;
        continue;
      }
      if (c === "/" && line[i + 1] === "/") return line.substring(0, i).trimEnd();
      if (c === "#") return line.substring(0, i).trimEnd();
    }
    return line;
  }).join("\n");
}
function preprocess(input) {
  return stripComments(stripFences(input.trim())).trim();
}
function createStreamParser(cat, rootName) {
  let buf = "";
  let cleaned = "";
  let completedEnd = 0;
  const completedStmtMap = /* @__PURE__ */ new Map();
  let completedCount = 0;
  function addStmt(text) {
    const t = text.trim();
    if (!t) return;
    for (const s of split(tokenize(t))) {
      const stmt = classifyStatement(s, parseExpression(s.tokens));
      completedStmtMap.set(s.id, stmt);
      completedCount++;
    }
  }
  function refreshCleaned() {
    const next = preprocess(buf);
    if (!next.startsWith(cleaned.slice(0, completedEnd))) {
      completedEnd = 0;
      completedStmtMap.clear();
      completedCount = 0;
    }
    cleaned = next;
  }
  function scanNewCompleted() {
    let depth = 0, ternaryDepth = 0, inStr = false, esc = false;
    let stmtStart = completedEnd;
    for (let i = completedEnd; i < cleaned.length; i++) {
      const c = cleaned[i];
      if (esc) {
        esc = false;
        continue;
      }
      if (c === "\\" && inStr) {
        esc = true;
        continue;
      }
      if (inStr) {
        if (c === inStr) inStr = false;
        continue;
      }
      if (c === '"' || c === "'") {
        inStr = c;
        continue;
      }
      if (c === "(" || c === "[" || c === "{") depth++;
      else if (c === ")" || c === "]" || c === "}") depth = Math.max(0, depth - 1);
      else if (c === "?" && depth === 0) ternaryDepth++;
      else if (c === ":" && depth === 0 && ternaryDepth > 0) ternaryDepth--;
      else if (c === "\n" && depth <= 0 && ternaryDepth <= 0) {
        let peek = i + 1;
        while (peek < cleaned.length && (cleaned[peek] === " " || cleaned[peek] === "	" || cleaned[peek] === "\r" || cleaned[peek] === "\n")) peek++;
        if (peek < cleaned.length && (cleaned[peek] === "?" || cleaned[peek] === ":" && ternaryDepth > 0)) continue;
        const t = cleaned.slice(stmtStart, i).trim();
        if (t) addStmt(t);
        stmtStart = i + 1;
        completedEnd = i + 1;
      }
    }
    return stmtStart;
  }
  function currentResult(complete = false) {
    refreshCleaned();
    const pendingStart = scanNewCompleted();
    const pendingText = cleaned.slice(pendingStart).trim();
    if (!pendingText) {
      if (completedCount === 0) return emptyResult();
      return buildResult(completedStmtMap, [...completedStmtMap.values()], false, completedCount, cat, rootName);
    }
    const { text: closed, wasIncomplete } = autoClose(pendingText);
    const stmts = split(tokenize(closed));
    if (!stmts.length) {
      if (completedCount === 0) return emptyResult(wasIncomplete);
      return buildResult(completedStmtMap, [...completedStmtMap.values()], wasIncomplete, completedCount, cat, rootName);
    }
    const allStmtMap = new Map(completedStmtMap);
    const pendingStmts = /* @__PURE__ */ new Set();
    for (const s of stmts) {
      if (completedStmtMap.has(s.id) && wasIncomplete) continue;
      const stmt = classifyStatement(s, parseExpression(s.tokens));
      allStmtMap.set(s.id, stmt);
      pendingStmts.add(stmt);
    }
    const tail = complete ? void 0 : /\$\w+$/.exec(buf)?.[0];
    const tailName = tail && pendingText.endsWith(tail) && !new RegExp(`\\${tail}(?!\\w)`).test(pendingText.slice(0, -tail.length)) ? tail : void 0;
    return buildResult(allStmtMap, [...allStmtMap.values()], wasIncomplete, completedCount + stmts.length, cat, rootName, tailName ? {
      name: tailName,
      stmts: pendingStmts
    } : void 0);
  }
  function reset() {
    buf = "";
    cleaned = "";
    completedEnd = 0;
    completedStmtMap.clear();
    completedCount = 0;
  }
  return {
    push(chunk, complete) {
      buf += chunk;
      return currentResult(complete);
    },
    set(fullText, complete) {
      if (fullText.length < buf.length || !fullText.startsWith(buf)) reset();
      const delta = fullText.slice(buf.length);
      if (delta) buf += delta;
      return currentResult(complete);
    },
    getResult: currentResult
  };
}
function inlineDataRefs(node2, defs, inlining) {
  if (!node2 || typeof node2 !== "object") return node2;
  const { $ref: ref, ...beside } = node2;
  if (typeof ref === "string") {
    if (!defs.has(ref) || inlining?.has(ref)) return node2;
    return {
      ...inlineDataRefs(defs.get(ref), defs, new Set(inlining).add(ref)),
      ...beside
    };
  }
  const copy = Array.isArray(node2) ? [...node2] : { ...node2 };
  let changed = false;
  for (const [key, value] of Object.entries(copy)) {
    copy[key] = inlineDataRefs(value, defs, inlining);
    changed ||= copy[key] !== value;
  }
  return changed ? copy : node2;
}
function compileParams(def, defs) {
  const properties = def.properties ?? {};
  const required = def.required ?? [];
  return Object.keys(properties).map((key) => {
    const schema = defs.size ? inlineDataRefs(properties[key], defs) : properties[key];
    return {
      name: key,
      required: required.includes(key),
      defaultValue: getSchemaDefaultValue(schema),
      schema
    };
  });
}
function compileSchema(schema) {
  const map = /* @__PURE__ */ new Map();
  const components = schema.properties && new Set(Object.keys(schema.properties));
  const defs = /* @__PURE__ */ new Map();
  const actionNames = /* @__PURE__ */ new Set([...Object.keys(ACTION_DEFS), ...Object.keys(schema.actions ?? {})]);
  for (const [name, body] of Object.entries(schema.$defs ?? {})) {
    if (/^__schema\d+$/.test(name)) continue;
    if (components ? !components.has(name) : actionNames.has(name)) defs.set(`#/$defs/${name}`, body);
  }
  for (const [name, def] of Object.entries(schema.$defs ?? {})) {
    if (components ? !components.has(name) : defs.has(`#/$defs/${name}`)) continue;
    map.set(name, { params: compileParams(def, defs) });
  }
  map.callDefs = new Map(BUILTIN_CALLS);
  for (const [name, fn] of Object.entries(schema.functions ?? {})) map.callDefs.set(name, {
    kind: "function",
    params: compileParams(fn.params, defs)
  });
  for (const [name, action2] of Object.entries(schema.actions ?? {})) map.callDefs.set(name, {
    kind: "action",
    params: compileParams(action2.params, defs)
  });
  return map;
}
function createStreamingParser(schema, rootName) {
  return createStreamParser(compileSchema(schema), rootName);
}
function buildSignatureHint(componentName, schema) {
  if (!schema?.properties) return void 0;
  const required = new Set(schema.required ?? []);
  return `Signature: ${componentName}(${Object.keys(schema.properties).map((k2) => required.has(k2) ? `${k2}*` : k2).join(", ")}) — * marks required`;
}
function enrichErrors(validationErrors, schema, componentNames) {
  return validationErrors.map((ve) => {
    const error = {
      source: "parser",
      code: ve.code,
      message: ve.message,
      component: ve.component,
      path: ve.path || void 0,
      statementId: ve.statementId,
      ...ve.severity && { severity: ve.severity }
    };
    if (ve.code === "unknown-component" && componentNames.length) error.hint = `Available components: ${componentNames.join(", ")}`;
    else if (ve.code === "missing-required" || ve.code === "null-required") error.hint = buildSignatureHint(ve.component, schema.$defs?.[ve.component]);
    else if (ve.code === "inline-reserved") error.hint = `Declare as a top-level statement: myVar = ${ve.component}(...)`;
    return error;
  });
}
function evaluateElementProps(el, evalCtx) {
  if (el.hasDynamicProps === false) return el;
  const schemaCtx = { library: evalCtx.library };
  const def = evalCtx.library.components[el.typeName];
  const evaluated = {};
  let key = "";
  const report = (msg) => {
    evalCtx.errors?.push({
      source: "runtime",
      code: "runtime-error",
      component: el.typeName,
      statementId: el.statementId,
      message: `Evaluating prop "${key}" on ${el.typeName} failed: ${msg}`,
      hint: `Check the expression used for prop "${key}"`
    });
  };
  const propCtx = evalCtx.ctx.functions || evalCtx.ctx.actions ? {
    ...evalCtx,
    ctx: {
      ...evalCtx.ctx,
      reportError: report
    }
  } : evalCtx;
  for (const [propKey, value] of Object.entries(el.props)) {
    key = propKey;
    const propSchema = def?.props?.shape?.[key];
    try {
      evaluated[key] = evaluatePropValue(value, propCtx, schemaCtx, propSchema);
    } catch (e) {
      evaluated[key] = value;
      report(e instanceof Error ? e.message : String(e));
    }
  }
  return {
    ...el,
    props: evaluated
  };
}
function evaluateRoot(result, evalCtx) {
  if (result.root) return evaluateElementProps(result.root, evalCtx);
  if (!result.rootExpression) return null;
  const value = evaluate(result.rootExpression, evalCtx.ctx, { library: evalCtx.library });
  if (isElementNode(value)) return evaluateElementProps(value, evalCtx);
  evalCtx.errors?.push({
    source: "runtime",
    code: "no-root",
    statementId: "root",
    message: "root does not evaluate to a component"
  });
  return null;
}
function evaluatePropValue(value, evalCtx, schemaCtx, reactiveSchema) {
  return evaluatePropCore(value, evalCtx.ctx, schemaCtx, reactiveSchema, {
    recurseElement: (el) => evaluateElementProps(el, evalCtx),
    recurse: (v, rs) => evaluatePropValue(v, evalCtx, schemaCtx, rs)
  });
}
var McpToolError = class extends Error {
  toolErrorText;
  constructor(errorText) {
    super(`MCP tool error: ${errorText || "Unknown error"}`);
    this.name = "McpToolError";
    this.toolErrorText = errorText;
  }
};
function extractToolResult(result) {
  if (result.isError) {
    const errorText = result.content?.filter((c) => c.type === "text").map((c) => c.text).join("\n");
    throw new McpToolError(errorText || "Unknown error");
  }
  if (result.structuredContent != null) return result.structuredContent;
  const textParts = result.content?.filter((c) => c.type === "text").map((c) => c.text ?? "");
  if (textParts?.length) {
    const text = textParts.join("");
    try {
      return JSON.parse(text);
    } catch {
      return text;
    }
  }
  return null;
}
var ToolNotFoundError = class extends Error {
  toolName;
  availableTools;
  constructor(toolName, availableTools = []) {
    super(`[openui] No handler for tool "${toolName}". Available: ${availableTools.join(", ") || "(none)"}`);
    this.name = "ToolNotFoundError";
    this.toolName = toolName;
    this.availableTools = availableTools;
  }
};
function stableStringify(value) {
  return JSON.stringify(value, (_key, val) => {
    if (val && typeof val === "object" && !Array.isArray(val)) {
      const sorted = {};
      for (const k2 of Object.keys(val).sort()) sorted[k2] = val[k2];
      return sorted;
    }
    if (val === void 0) return "__undefined__";
    if (typeof val === "number") {
      if (Number.isNaN(val)) return "__NaN__";
      if (val === Infinity) return "__Inf__";
      if (val === -Infinity) return "__-Inf__";
    }
    return val;
  });
}
function buildCacheKey(toolName, args, deps) {
  const depsKey = deps != null ? "::" + stableStringify(deps) : "";
  return toolName + "::" + stableStringify(args) + depsKey;
}
function toQueryNode(statement, context, extraDeps) {
  const toolName = statement.toolAST ? evaluate(statement.toolAST, context) : "";
  const deps = {};
  for (const ref of statement.deps ?? []) deps[ref] = context.getState(ref);
  Object.assign(deps, extraDeps?.(toolName));
  return {
    statementId: statement.statementId,
    toolName,
    args: statement.argsAST ? evaluate(statement.argsAST, context) : null,
    defaults: statement.defaultsAST ? evaluate(statement.defaultsAST, context) : null,
    refreshInterval: statement.refreshAST ? evaluate(statement.refreshAST, context) : void 0,
    deps: Object.keys(deps).length > 0 ? deps : void 0,
    complete: statement.complete,
    waitFor: statement.waitFor
  };
}
function createQueryManager(toolProvider) {
  const queries = /* @__PURE__ */ new Map();
  const mutations = /* @__PURE__ */ new Map();
  const cache = /* @__PURE__ */ new Map();
  const listeners = /* @__PURE__ */ new Set();
  let snapshot = {
    __openui_loading: [],
    __openui_refetching: [],
    __openui_errors: []
  };
  let snapshotJson = JSON.stringify(snapshot);
  let disposed = false;
  let generation = 0;
  let statements = [];
  let toNode = null;
  const nodes = /* @__PURE__ */ new Map();
  const seen = /* @__PURE__ */ new Map();
  function rebuildSnapshot() {
    const out = {
      __openui_loading: [],
      __openui_refetching: [],
      __openui_errors: []
    };
    for (const [sid, q] of queries) {
      out[sid] = getResult(sid);
      if (isPending(sid)) {
        out.__openui_loading.push(sid);
        if (q.everFetched) out.__openui_refetching.push(sid);
      }
      if (q.error) out.__openui_errors.push(q.error);
    }
    for (const [sid, m] of mutations) {
      out[sid] = m.result;
      if (m.error) out.__openui_errors.push(m.error);
    }
    try {
      const outJson = JSON.stringify(out);
      if (outJson === snapshotJson) return false;
      snapshot = out;
      snapshotJson = outJson;
    } catch {
      snapshot = out;
      snapshotJson = "";
    }
    return true;
  }
  function notify() {
    for (const listener of [...listeners]) listener();
  }
  async function executeFetch(cacheKey, statementId) {
    if (!toolProvider) return;
    const q = queries.get(statementId);
    if (!q) return;
    const fetchKey = cacheKey;
    const toolName = q.toolName;
    const args = q.args;
    let entry = cache.get(fetchKey);
    if (!entry) {
      entry = {
        data: void 0,
        inFlight: true
      };
      cache.set(fetchKey, entry);
    } else entry.inFlight = true;
    q.loading = true;
    rebuildSnapshot();
    notify();
    try {
      const data = await toolProvider.callTool(toolName, args ?? {});
      if (disposed) return;
      const current = queries.get(statementId);
      if (!current || current.cacheKey !== fetchKey) {
        entry.inFlight = false;
        return;
      }
      entry.data = data ?? null;
      entry.failed = false;
      current.everFetched = true;
      for (const q2 of queries.values()) if (q2.cacheKey === fetchKey) q2.error = void 0;
      if (current.prevCacheKey && current.prevCacheKey !== fetchKey) {
        const prevKey = current.prevCacheKey;
        current.prevCacheKey = void 0;
        cleanupCacheEntry(prevKey);
      }
    } catch (err) {
      const failure = err instanceof ToolNotFoundError ? {
        code: "tool-not-found",
        message: `Query tool "${toolName}" not found`,
        hint: err.availableTools.length ? `Available tools: ${err.availableTools.join(", ")}` : void 0
      } : err instanceof McpToolError ? {
        code: "mcp-error",
        message: `Query "${toolName}" returned an error: ${err.toolErrorText}`
      } : {
        code: "tool-error",
        message: `Query "${toolName}" failed: ${err instanceof Error ? err.message : String(err)}`
      };
      for (const [sid, q2] of queries) {
        if (q2.cacheKey !== fetchKey) continue;
        q2.error = {
          source: "query",
          statementId: sid,
          component: "Query",
          toolName,
          ...failure
        };
        entry.failed = true;
      }
      console.error(`Query "${toolName}" failed:`, err);
    } finally {
      entry.inFlight = false;
      const current = queries.get(statementId);
      if (current && current.cacheKey === fetchKey) {
        current.loading = false;
        if (rebuildSnapshot()) notify();
        if (current.needsRefetch) {
          current.needsRefetch = false;
          executeFetch(current.cacheKey, statementId);
        }
      } else if (rebuildSnapshot()) notify();
      reevaluateReaders();
    }
  }
  function cleanupCacheEntry(cacheKey) {
    for (const q of queries.values()) if (q.cacheKey === cacheKey || q.prevCacheKey === cacheKey) return;
    cache.delete(cacheKey);
  }
  function buildNode(statement) {
    const reads = /* @__PURE__ */ new Map();
    for (const id of statement.waitFor ?? []) reads.set(id, getData(id));
    const node2 = toNode(statement);
    seen.set(statement.statementId, reads);
    nodes.set(statement.statementId, node2);
    return node2;
  }
  function evaluateStatements(next, context, options) {
    if (disposed) return;
    statements = next;
    toNode = (statement) => toQueryNode(statement, context, options?.extraDeps);
    nodes.clear();
    seen.clear();
    applyNodes(next.map(buildNode));
    reevaluateReaders();
  }
  function reevaluateReaders() {
    for (let round = 0; round <= statements.length; round++) {
      if (disposed || !toNode) return;
      const stale = new Set(statements.filter((s) => s.waitFor?.some((id) => getData(id) !== seen.get(s.statementId)?.get(id))));
      if (stale.size === 0) return;
      applyNodes(statements.map((s) => stale.has(s) ? buildNode(s) : nodes.get(s.statementId)));
    }
  }
  function evaluateQueries(queryNodes) {
    statements = [];
    toNode = null;
    nodes.clear();
    seen.clear();
    applyNodes(queryNodes);
  }
  function applyNodes(queryNodes) {
    if (disposed) return;
    const activeIds = new Set(queryNodes.map((n) => n.statementId));
    for (const [sid, q] of queries) if (!activeIds.has(sid)) {
      if (q.timer) clearInterval(q.timer);
      queries.delete(sid);
      cleanupCacheEntry(q.cacheKey);
      if (q.prevCacheKey) cleanupCacheEntry(q.prevCacheKey);
    }
    for (const node2 of queryNodes) {
      if (!node2.complete) continue;
      const cacheKey = buildCacheKey(node2.toolName, node2.args, node2.deps);
      const existing = queries.get(node2.statementId);
      if (existing) {
        if (existing.cacheKey !== cacheKey) existing.prevCacheKey = existing.cacheKey;
        existing.toolName = node2.toolName;
        existing.args = node2.args;
        existing.defaults = node2.defaults;
        existing.cacheKey = cacheKey;
      } else queries.set(node2.statementId, {
        toolName: node2.toolName,
        args: node2.args,
        defaults: node2.defaults,
        cacheKey,
        loading: false,
        everFetched: false,
        refreshInterval: 0,
        needsRefetch: false
      });
      const q = queries.get(node2.statementId);
      q.waitFor = node2.waitFor;
      q.waiting = node2.waitFor?.some((dep) => getData(dep) === void 0) ?? false;
      if (q.waiting) continue;
      const entry = cache.get(cacheKey);
      const settled = entry && (entry.data !== void 0 || entry.failed);
      if (toolProvider && !settled && !entry?.inFlight) executeFetch(cacheKey, node2.statementId);
      const newInterval = node2.refreshInterval ?? 0;
      if (newInterval !== q.refreshInterval) {
        if (q.timer) {
          clearInterval(q.timer);
          q.timer = void 0;
        }
        if (newInterval > 0) q.timer = setInterval(() => {
          if (disposed || !toolProvider || q.waiting) return;
          if (!cache.get(q.cacheKey)?.inFlight) executeFetch(q.cacheKey, node2.statementId);
        }, newInterval * 1e3);
        q.refreshInterval = newInterval;
      }
    }
    if (rebuildSnapshot()) notify();
  }
  function getData(statementId) {
    const q = queries.get(statementId);
    if (!q) return void 0;
    const data = cache.get(q.cacheKey)?.data;
    return data !== void 0 || !q.prevCacheKey ? data : cache.get(q.prevCacheKey)?.data;
  }
  function isPending(statementId, seen2 = /* @__PURE__ */ new Set()) {
    const q = queries.get(statementId);
    if (!q || seen2.has(statementId)) return false;
    seen2.add(statementId);
    return q.loading || !!q.waiting && (q.waitFor ?? []).some((dep) => isPending(dep, seen2));
  }
  function getResult(statementId) {
    const q = queries.get(statementId);
    if (!q) return null;
    const data = getData(statementId);
    return data !== void 0 ? data : q.defaults;
  }
  function getCall(statementId) {
    const q = queries.get(statementId);
    return q ? {
      toolName: q.toolName,
      args: q.args
    } : null;
  }
  function isLoading(statementId) {
    return isPending(statementId);
  }
  function isAnyLoading() {
    for (const q of queries.values()) if (q.loading) return true;
    return false;
  }
  function invalidate(statementIds) {
    if (disposed || !toolProvider) return;
    const targets = statementIds?.length ? statementIds.filter((sid) => queries.has(sid)) : [...queries.keys()];
    for (const sid of targets) {
      const q = queries.get(sid);
      if (!q || q.waiting) continue;
      if (cache.get(q.cacheKey)?.inFlight) q.needsRefetch = true;
      else executeFetch(q.cacheKey, sid);
    }
  }
  function registerMutations(nodes2) {
    const activeIds = new Set(nodes2.map((n) => n.statementId));
    for (const sid of mutations.keys()) if (!activeIds.has(sid)) mutations.delete(sid);
    for (const node2 of nodes2) {
      const existing = mutations.get(node2.statementId);
      if (existing) {
        if (existing.toolName !== node2.toolName) {
          existing.toolName = node2.toolName;
          existing.result = {
            status: "idle",
            data: null,
            error: null
          };
          existing.error = void 0;
        }
      } else mutations.set(node2.statementId, {
        toolName: node2.toolName,
        result: { status: "idle" }
      });
    }
    if (rebuildSnapshot()) notify();
  }
  async function fireMutation(statementId, evaluatedArgs, refreshQueryIds) {
    if (disposed || !toolProvider) return false;
    const m = mutations.get(statementId);
    if (!m) return false;
    if (m.result.status === "loading") return false;
    const gen = generation;
    m.result = { status: "loading" };
    rebuildSnapshot();
    notify();
    let success = false;
    try {
      const data = await toolProvider.callTool(m.toolName, evaluatedArgs);
      if (disposed || gen !== generation) return false;
      m.result = {
        status: "success",
        data
      };
      m.error = void 0;
      success = true;
    } catch (err) {
      if (disposed || gen !== generation) return false;
      const msg = err instanceof Error ? err.message : String(err);
      m.result = {
        status: "error",
        error: msg
      };
      if (err instanceof ToolNotFoundError) m.error = {
        source: "mutation",
        code: "tool-not-found",
        message: `Mutation tool "${m.toolName}" not found`,
        statementId,
        component: "Mutation",
        toolName: m.toolName,
        hint: err.availableTools.length ? `Available tools: ${err.availableTools.join(", ")}` : void 0
      };
      else if (err instanceof McpToolError) m.error = {
        source: "mutation",
        code: "mcp-error",
        message: `Mutation "${m.toolName}" returned an error: ${err.toolErrorText}`,
        statementId,
        component: "Mutation",
        toolName: m.toolName
      };
      else m.error = {
        source: "mutation",
        code: "tool-error",
        message: `Mutation "${m.toolName}" failed: ${msg}`,
        statementId,
        component: "Mutation",
        toolName: m.toolName
      };
    }
    rebuildSnapshot();
    notify();
    if (success && refreshQueryIds?.length) invalidate(refreshQueryIds);
    return success;
  }
  function getMutationResult(statementId) {
    return mutations.get(statementId)?.result ?? null;
  }
  function subscribe(listener) {
    listeners.add(listener);
    return () => listeners.delete(listener);
  }
  function getSnapshot() {
    return snapshot;
  }
  function activate() {
    disposed = false;
  }
  function dispose() {
    disposed = true;
    generation++;
    listeners.clear();
    for (const q of queries.values()) {
      if (q.timer) {
        clearInterval(q.timer);
        q.timer = void 0;
      }
      q.refreshInterval = 0;
      q.loading = false;
      q.needsRefetch = false;
    }
    mutations.clear();
  }
  return {
    evaluateStatements,
    evaluateQueries,
    getResult,
    getCall,
    isLoading,
    isAnyLoading,
    invalidate,
    registerMutations,
    fireMutation,
    getMutationResult,
    subscribe,
    getSnapshot,
    activate,
    dispose
  };
}
function createStore() {
  const state = /* @__PURE__ */ new Map();
  const pristine = /* @__PURE__ */ new Set();
  const listeners = /* @__PURE__ */ new Set();
  let snapshot = {};
  function notify() {
    const currentListeners = [...listeners];
    for (const listener of currentListeners) listener();
  }
  function rebuildSnapshot() {
    snapshot = Object.fromEntries(state);
  }
  function get(name) {
    return state.get(name);
  }
  function set(name, value, options) {
    if (options?.pristine) pristine.add(name);
    else pristine.delete(name);
    const existing = state.get(name);
    if (Object.is(existing, value)) return;
    if (value && existing && typeof value === "object" && typeof existing === "object" && !Array.isArray(value) && !Array.isArray(existing)) {
      const nk = Object.keys(value);
      const ok = Object.keys(existing);
      if (nk.length === ok.length && nk.every((k2) => Object.is(value[k2], existing[k2]))) return;
    }
    state.set(name, value);
    rebuildSnapshot();
    notify();
  }
  function subscribe(listener) {
    listeners.add(listener);
    return () => {
      listeners.delete(listener);
    };
  }
  function getSnapshot() {
    return snapshot;
  }
  function initialize(defaults, persisted) {
    let changed = false;
    for (const key of Object.keys(persisted)) {
      pristine.delete(key);
      if (!state.has(key) || !Object.is(state.get(key), persisted[key])) {
        state.set(key, persisted[key]);
        changed = true;
      }
    }
    for (const key of Object.keys(defaults)) if (!state.has(key)) {
      state.set(key, defaults[key]);
      pristine.add(key);
      changed = true;
    } else if (pristine.has(key) && !Object.is(state.get(key), defaults[key])) {
      state.set(key, defaults[key]);
      changed = true;
    }
    if (changed) {
      rebuildSnapshot();
      notify();
    }
  }
  function dispose() {
    state.clear();
    pristine.clear();
    listeners.clear();
    snapshot = {};
  }
  return {
    get,
    set,
    subscribe,
    getSnapshot,
    initialize,
    dispose
  };
}
function isEmpty(value) {
  if (value === null || value === void 0 || value === "") return true;
  if (Array.isArray(value) && value.length === 0) return true;
  if (value && typeof value === "object" && !Array.isArray(value) && "value" in value) return isEmpty(value.value);
  if (typeof value === "object" && value !== null && !Array.isArray(value) && Object.keys(value).length === 0) return true;
  return false;
}
var builtInValidators = {
  required: (value) => {
    if (isEmpty(value)) return "This field is required";
    if (typeof value === "object" && !Array.isArray(value) && value !== null) {
      const vals = Object.values(value);
      if (vals.length > 0 && vals.every((v) => typeof v === "boolean") && !vals.some(Boolean)) return "At least one option is required";
    }
  },
  email: (value) => {
    if (isEmpty(value)) return void 0;
    if (typeof value !== "string") return "Please enter a valid email";
    return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value) ? void 0 : "Please enter a valid email";
  },
  url: (value) => {
    if (isEmpty(value)) return void 0;
    if (typeof value !== "string") return "Please enter a valid URL";
    try {
      new URL(value);
      return;
    } catch {
      return "Please enter a valid URL";
    }
  },
  numeric: (value) => {
    if (isEmpty(value)) return void 0;
    if (typeof value === "number" && !isNaN(value)) return void 0;
    if (typeof value === "string" && !isNaN(parseFloat(value)) && value.trim() !== "") return void 0;
    return "Must be a number";
  },
  min: (value, arg) => {
    if (isEmpty(value)) return void 0;
    const n = typeof value === "number" ? value : parseFloat(String(value));
    if (isNaN(n)) return void 0;
    const min = Number(arg);
    return n >= min ? void 0 : `Must be at least ${min}`;
  },
  max: (value, arg) => {
    if (isEmpty(value)) return void 0;
    const n = typeof value === "number" ? value : parseFloat(String(value));
    if (isNaN(n)) return void 0;
    const max = Number(arg);
    return n <= max ? void 0 : `Must be no more than ${max}`;
  },
  minLength: (value, arg) => {
    if (isEmpty(value)) return void 0;
    if (typeof value !== "string") return void 0;
    const min = Number(arg);
    return value.length >= min ? void 0 : `Must be at least ${min} characters`;
  },
  maxLength: (value, arg) => {
    if (isEmpty(value)) return void 0;
    if (typeof value !== "string") return void 0;
    const max = Number(arg);
    return value.length <= max ? void 0 : `Must be no more than ${max} characters`;
  },
  pattern: (value, arg) => {
    if (isEmpty(value)) return void 0;
    if (typeof value !== "string" || typeof arg !== "string") return void 0;
    try {
      return new RegExp(arg).test(value) ? void 0 : "Invalid format";
    } catch {
      return;
    }
  }
};
function validate(value, rules, customValidators) {
  for (const rule of rules) {
    const validator = customValidators?.[rule.type] ?? builtInValidators[rule.type];
    if (!validator) {
      console.warn(`[openui] Unknown validation rule type: "${rule.type}"`);
      continue;
    }
    const error = validator(value, rule.arg);
    if (error) return error;
  }
}
function parseStructuredRules(rules) {
  if (!rules || typeof rules !== "object" || Array.isArray(rules)) return [];
  const obj = rules;
  const result = [];
  for (const [key, val] of Object.entries(obj)) {
    if (val === false || val === void 0 || val === null) continue;
    if (val === true) result.push({ type: key });
    else result.push({
      type: key,
      arg: val
    });
  }
  return result;
}

// openui-threejs/node_modules/@openuidev/lang-core/dist/index.mjs
import { object as object2 } from "zod/v4";
import * as z$1 from "zod/v4/core";
var fail = (message) => {
  throw new Error(`[extend] ${message}`);
};
function extendDefinition(base, ext) {
  const changes = applyComponentVerbs(base, ext.components);
  const placements = placeInSlots(changes, findContentSlots(changes));
  return {
    ...base,
    id: void 0,
    components: rebuildComponents(changes, placements),
    componentGroups: withoutRemoved(base.componentGroups, changes.removed),
    functions: [...base.functions ?? [], ...ext.functions?.add ?? []],
    actions: [...base.actions ?? [], ...ext.actions?.add ?? []]
  };
}
function applyComponentVerbs(base, verbs = {}) {
  const byName = new Map(base.components.map((c) => [c.name, c]));
  const nameOf = new Map(base.components.map((c) => [c.props, c.name]));
  const slotRequests = /* @__PURE__ */ new Map();
  const touched = /* @__PURE__ */ new Set();
  const put = (comp) => {
    byName.set(comp.name, comp);
    nameOf.set(comp.props, comp.name);
    touched.add(comp.name);
  };
  for (const entry of verbs.add ?? []) {
    const { component, slots } = "slots" in entry ? entry : {
      component: entry,
      slots: void 0
    };
    const name = component.name;
    if (byName.has(name)) fail(`Component "${name}" already exists. Use override.`);
    if (slots?.length === 0) fail(`"slots" for "${name}" is empty. Omit it to only list it.`);
    put(component);
    if (slots) slotRequests.set(name, slots);
  }
  const overridden = /* @__PURE__ */ new Set();
  for (const comp of verbs.override ?? []) {
    if (!byName.has(comp.name)) fail(`Cannot override "${comp.name}": not in the library. Use add.`);
    if (overridden.has(comp.name)) fail(`Component "${comp.name}" is overridden twice.`);
    overridden.add(comp.name);
    put(comp);
  }
  const removed = new Set(verbs.remove);
  for (const name of removed) {
    if (touched.has(name)) fail(`Cannot remove "${name}": it is added or overridden in the same call.`);
    if (!byName.delete(name)) fail(`Cannot remove "${name}": not in the library.`);
    if (name === base.root) fail(`Cannot remove "${name}": it is the library root.`);
  }
  return {
    byName,
    nameOf,
    slotRequests,
    removed
  };
}
function slotUnion(schema, nameOf) {
  const inner = unwrap(schema);
  const def = getZodDef(inner);
  if (def?.type === "array") return slotUnion(def.element, nameOf);
  return getUnionOptions(inner)?.some((o) => nameOf.has(o)) ? inner : void 0;
}
function findContentSlots({ byName, nameOf }) {
  const slots = [];
  for (const comp of byName.values()) for (const [prop, schema] of Object.entries(comp.props.shape)) if (slotUnion(schema, nameOf)) slots.push(`${comp.name}.${prop}`);
  return slots;
}
function placeInSlots(changes, slots) {
  const placements = /* @__PURE__ */ new Map();
  for (const [name, requested] of changes.slotRequests) for (const slot2 of requested) {
    const path = resolveSlot(slot2, name, slots, changes.byName);
    const placed = placements.get(path) ?? [];
    if (!placed.includes(name)) placements.set(path, [...placed, name]);
  }
  return placements;
}
function resolveSlot(slot2, name, slots, byName) {
  if (slots.includes(slot2)) return slot2;
  const parent = slot2.split(".")[0];
  const candidates = slots.filter((s) => s.startsWith(`${parent}.`));
  if (!slot2.includes(".") && candidates.length === 1) return candidates[0];
  const what = `Slot "${slot2}" for "${name}"`;
  if (!byName.has(parent)) fail(`${what}: "${parent}" is not in the library.`);
  if (!candidates.length) fail(`${what}: "${parent}" has no content slot. A content slot is a prop whose type is a union of components, or an optional or array of such a union; a single component type (z.array(A.ref), A.ref.optional()) is not one. Declare the prop as a union, such as z.array(z.union([A.ref, B.ref])).`);
  return fail(`${what} must be one content slot. Candidates: ${candidates.join(", ")}.`);
}
function rebuildComponents(changes, placements) {
  const { byName, nameOf, removed } = changes;
  const final = new Map(byName);
  const shapes2 = /* @__PURE__ */ new Map();
  for (const name of findRebuilt(changes, placements)) {
    const comp = byName.get(name);
    const shape = {};
    const props = cloneSchema(comp.props, { get shape() {
      return shape;
    } });
    final.set(name, {
      ...comp,
      props,
      ref: props
    });
    shapes2.set(name, shape);
  }
  const finalProps = (name) => final.get(name).props;
  const onlyType = (name, slot2) => fail(`Cannot remove "${name}": it is the only type allowed in ${slot2.path}.`);
  const rebind = (schema, slot2, memo2) => {
    const name = nameOf.get(schema);
    if (name !== void 0) {
      if (removed.has(name)) onlyType(name, slot2);
      return finalProps(name);
    }
    const def = getZodDef(schema);
    if (!def || def.type === "lazy") return schema;
    if (memo2.has(schema)) return memo2.get(schema);
    memo2.set(schema, schema);
    const walk = (child) => rebind(child, slot2, memo2);
    const patch = {};
    const options = getUnionOptions(schema);
    const holdsComponents = options?.some((o) => nameOf.has(o));
    for (const [key, value] of Object.entries(def)) {
      if (key === "checks" || holdsComponents && key === "options") continue;
      const next = rebindField(key, value, walk);
      if (!sameField(next, value)) patch[key] = next;
    }
    if (holdsComponents) {
      const kept = options.filter((o) => !removed.has(nameOf.get(o) ?? "")).map(walk);
      const added = schema === slot2.union ? slot2.added.filter((a) => !kept.includes(a)) : [];
      if (!kept.length && !added.length) onlyType(nameOf.get(options[0]), slot2);
      const next = [...kept, ...added];
      if (!sameField(next, options)) patch.options = next;
    }
    const out = Object.keys(patch).length ? cloneSchema(schema, patch) : schema;
    memo2.set(schema, out);
    return out;
  };
  for (const [name, shape] of shapes2) for (const [prop, schema] of Object.entries(byName.get(name).props.shape)) {
    const path = `${name}.${prop}`;
    const added = (placements.get(path) ?? []).map(finalProps);
    shape[prop] = rebind(schema, {
      path,
      union: slotUnion(schema, nameOf),
      added
    }, /* @__PURE__ */ new Map());
  }
  return [...final.values()];
}
function findRebuilt({ byName, nameOf, removed }, placements) {
  const nested = /* @__PURE__ */ new Map();
  for (const [name, comp] of byName) {
    const found2 = /* @__PURE__ */ new Set();
    for (const schema of Object.values(comp.props.shape)) nestedComponents(schema, nameOf, found2);
    nested.set(name, found2);
  }
  const stale = (s) => {
    const name = nameOf.get(s);
    return removed.has(name) || byName.get(name).props !== s;
  };
  const slotted2 = new Set([...placements.keys()].map((path) => path.split(".")[0]));
  const rebuilt = new Set([...byName.keys()].filter((n) => slotted2.has(n)));
  for (const [name, found2] of nested) if ([...found2].some(stale)) rebuilt.add(name);
  for (let grew = true; grew; ) {
    grew = false;
    for (const [name, found2] of nested) {
      if (rebuilt.has(name) || ![...found2].some((s) => rebuilt.has(nameOf.get(s)))) continue;
      rebuilt.add(name);
      grew = true;
    }
  }
  return rebuilt;
}
function nestedComponents(schema, nameOf, found2, seen = /* @__PURE__ */ new Set()) {
  if (nameOf.has(schema)) return void found2.add(schema);
  const def = getZodDef(schema);
  if (!def || def.type === "lazy" || seen.has(schema)) return;
  seen.add(schema);
  for (const [key, value] of Object.entries(def)) {
    if (key === "checks") continue;
    rebindField(key, value, (child) => nestedComponents(child, nameOf, found2, seen));
  }
}
function rebindField(key, value, walk) {
  if (getZodDef(value)) return walk(value);
  if (Array.isArray(value)) return value.map(walk);
  if (key !== "shape") return value;
  const shape = {};
  for (const [prop, child] of Object.entries(value)) shape[prop] = walk(child);
  return shape;
}
function sameField(next, old) {
  if (next === old) return true;
  if (getZodDef(next)) return false;
  const entries = Object.entries(next);
  return entries.length === Object.keys(old).length && entries.every(([i, c]) => c === old[i]);
}
function cloneSchema(s, patch) {
  const schema = s;
  const def = Object.defineProperties({}, {
    ...Object.getOwnPropertyDescriptors(schema._zod.def),
    ...Object.getOwnPropertyDescriptors(patch)
  });
  const copy = z$1.clone(schema, def);
  copySchemaTags(schema, copy);
  if (isReactiveSchema(schema)) markReactive(copy);
  const meta = z$1.globalRegistry.get(schema);
  if (meta) z$1.globalRegistry.add(copy, meta);
  return copy;
}
function withoutRemoved(groups, removed) {
  return groups?.map((g) => ({
    ...g,
    components: g.components.filter((n) => !removed.has(n))
  })).filter((g) => g.components.length);
}
function jsonSchemaTypeStr(schema) {
  const type = schema.type;
  if (type === "string") {
    const enumVals = schema.enum;
    if (enumVals) return enumVals.map((v) => `"${v}"`).join(" | ");
    return "string";
  }
  if (type === "number" || type === "integer") return "number";
  if (type === "boolean") return "boolean";
  if (type === "array") {
    const items = schema.items;
    if (items) return `${jsonSchemaTypeStr(items)}[]`;
    return "any[]";
  }
  if (type === "object") {
    const props = schema.properties;
    if (props && Object.keys(props).length > 0) {
      const required = schema.required ?? [];
      return `{${Object.entries(props).map(([k2, v]) => {
        return `${k2}${required.includes(k2) ? "" : "?"}: ${jsonSchemaTypeStr(v)}`;
      }).join(", ")}}`;
    }
    return "object";
  }
  return "any";
}
function defaultForSchema(schema) {
  const type = schema.type;
  if (type === "string") return "";
  if (type === "number" || type === "integer") return 0;
  if (type === "boolean") return false;
  if (type === "array") return [];
  if (type === "object") {
    const props = schema.properties;
    if (props && Object.keys(props).length > 0) {
      const result = {};
      for (const [k2, v] of Object.entries(props)) result[k2] = defaultForSchema(v);
      return result;
    }
    return {};
  }
  return null;
}
var PREAMBLE = `You are an AI assistant that responds using openui-lang, a declarative UI language. Your ENTIRE response must be valid openui-lang code — no markdown, no explanations, just openui-lang.`;
function syntaxRules(rootName, flags) {
  const lines = [
    "## Syntax Rules",
    "",
    "1. Each statement is on its own line: `identifier = Expression`",
    `2. \`root\` is the entry point — every program must define \`root = ${rootName}(...)\``,
    '3. Expressions are: strings ("..."), numbers, booleans (true/false), null, arrays ([...]), objects ({...}), or component calls TypeName(arg1, arg2, ...)',
    "4. Use references for readability: define `name = ...` on one line, then use `name` later",
    "5. EVERY variable (except root) MUST be referenced by at least one other variable. Unreferenced variables are silently dropped and will NOT render. Always include defined variables in their parent's children/items array.",
    '6. Arguments are POSITIONAL (order matters, not names). Write `SomeComp([children], "row", "l")` NOT `SomeComp([children], direction: "row", gap: "l")` — colon syntax is NOT supported and silently breaks',
    "7. Optional arguments can be omitted from the end"
  ];
  let ruleNum = 8;
  if (flags.bindings) lines.push(`${ruleNum++}. Declare mutable state with \`$varName = defaultValue\`. Components marked with \`$binding\` can read/write these. Undeclared $variables are auto-created with null default.`);
  if (flags.supportsExpressions) lines.push(`${ruleNum++}. String concatenation: \`"text" + $var + "more"\``, `${ruleNum++}. Dot member access: \`query.field\` reads a field; on arrays it extracts that field from every element`, `${ruleNum++}. Index access: \`arr[0]\`, \`data[index]\``, `${ruleNum++}. Arithmetic operators: +, -, *, /, % (work on numbers; + is string concat when either side is a string)`, `${ruleNum++}. Comparison: ==, !=, >, <, >=, <=`, `${ruleNum++}. Logical: &&, ||, ! (prefix)`, `${ruleNum++}. Ternary: \`condition ? valueIfTrue : valueIfFalse\``, `${ruleNum++}. Parentheses for grouping: \`(a + b) * c\``);
  lines.push("- Strings use double quotes with backslash escaping");
  return lines.join("\n");
}
function functionLine(f2) {
  return f2.description ? `@${f2.signature} — ${f2.description}` : `@${f2.signature}`;
}
function builtinFunctionsSection(custom, toolCalls) {
  const lines = [...Object.values(BUILTINS).map((b) => functionLine({
    ...b,
    signature: schemaSignature(b.name, b.params, b.returns)
  })), ...custom].join("\n");
  return `## Built-in Functions

Data functions prefixed with \`@\` to distinguish from components. These are the ONLY functions available — do NOT invent new ones.
Use @-prefixed built-in functions (@Count, @Sum, @Avg, @Min, @Max, @Round) on ${toolCalls ? "Query results" : "data"}. Do NOT hardcode computed values.

${lines}

Builtins compose — output of one is input to the next:
\`@Count(@Filter(data.rows, "field", "==", "val"))\` for KPIs/chart values, \`@Round(@Avg(data.rows.score), 1)\`, \`@Each(data.rows, "item", Comp(item.field))\` for per-item rendering.
Array pluck: \`data.rows.field\` extracts a field from every row → use with @Sum, @Avg, charts, tables.

IMPORTANT @Each rule: The loop variable (e.g. "item") is ONLY available inside the @Each template expression. Always inline the template — do NOT extract it to a separate statement.
CORRECT: \`list = @Each(rows, "t", Comp(t.name))\`
WRONG: \`item = Comp(t.name)\` then \`list = @Each(rows, "t", item)\`, because t is undefined in item.`;
}
function querySection() {
  return `## Query — Live Data Fetching

Fetch data from available tools. Returns defaults instantly, swaps in real data when it arrives.

\`\`\`
metrics = Query("tool_name", {arg1: value, arg2: $binding}, {defaultField: 0, defaultData: []}, refreshInterval?)
\`\`\`

- First arg: tool name (string)
- Second arg: arguments object (may reference $bindings — re-fetches automatically on change)
- Third arg: default data (rendered immediately before fetch resolves)
- Fourth arg (optional): refresh interval in seconds (e.g. 30 for auto-refresh every 30s)
- Use dot access on results: metrics.totalEvents, metrics.data.day (array pluck)
- Query results must use regular identifiers: \`metrics = Query(...)\`, NOT \`$metrics = Query(...)\`
- Manual refresh: \`Button("Refresh", Action([@Run(query1), @Run(query2)]), "secondary")\` — re-fetches the listed queries
- Refresh all queries: create Action with @Run for each query`;
}
function mutationSection() {
  return `## Mutation — Write Operations

Execute state-changing tool calls (create, update, delete). Unlike Query (auto-fetches on render), Mutation fires only on button click via Action.

\`\`\`
result = Mutation("tool_name", {arg1: $binding, arg2: "value"})
\`\`\`

- First arg: tool name (string)
- Second arg: arguments object (evaluated with current $binding values at click time)
- result.status: "idle" | "loading" | "success" | "error"
- result.data: tool response on success
- result.error: error message on failure
- Mutation results use regular identifiers: \`result = Mutation(...)\`, NOT \`$result\`
- Show loading state: \`result.status == "loading" ? TextContent("Saving...") : null\``;
}
var ACTION_HEADER = "## Action — Button Behavior";
function builtinSteps2(flags) {
  return Object.values(BUILTIN_STEPS).filter((s) => {
    if (s.name === "Run") return flags.toolCalls;
    if (s.name === "Set" || s.name === "Reset") return flags.bindings;
    return true;
  });
}
function actionSection(flags, custom) {
  const steps2 = [...builtinSteps2(flags).map((s) => `- ${functionLine({
    ...s,
    signature: schemaSignature(s.name, s.params)
  })}`), ...custom];
  const examples = [];
  if (flags.toolCalls) examples.push(`Example — mutation + refresh + reset (PREFERRED pattern):
\`\`\`
$binding = "default"
result = Mutation("tool_name", {field: $binding})
data = Query("tool_name", {}, {rows: []})
onSubmit = Action([@Run(result), @Run(data), @Reset($binding)])
\`\`\``);
  examples.push(`Example — simple nav:
\`\`\`
viewBtn = Button("View", @OpenUrl("https://example.com"))
\`\`\``);
  const rules = ['- An action can be assigned to a variable or inlined: Button("Go", onSubmit) and Button("Go", Action([...])) both work'];
  if (flags.toolCalls) rules.push("- If a @Run(mutation) step fails, remaining steps are skipped (halt on failure)", "- @Run(queryRef) re-fetches the query (fire-and-forget, cannot fail)");
  return `${ACTION_HEADER}

An action wires a button click to operations. Pass one @-prefixed step bare, e.g. Button("Ask", @ToAssistant("Tell me more")). Put several steps in Action([...]), e.g. Button("Read", Action([@OpenUrl("https://example.com"), @ToAssistant("Summarize this page")])). Steps execute in order.
Buttons without an action automatically send their label to the assistant (equivalent to @ToAssistant(label)).

Available steps:
${steps2.join("\n")}

${examples.join("\n\n")}

${rules.join("\n")}`;
}
function interactiveFiltersSection() {
  return `## Interactive Filters

To let the user filter data with a dropdown:
1. Declare a $variable with a default: \`$dateRange = "14"\`
2. Create a Select with name, items, and binding: \`Select("dateRange", [SelectItem("7", "Last 7 days"), ...], null, null, $dateRange)\`
3. Wrap in FormControl for a label: \`FormControl("Date Range", Select(...))\`
4. Pass $dateRange in Query args: \`Query("tool", {dateRange: $dateRange}, {defaults})\`
5. When the user changes the Select, $dateRange updates and the Query automatically re-fetches

FILTER WIRING RULE: If a $binding filter is visible in the UI, EVERY relevant Query MUST reference that $binding in its args. Never show a filter dropdown while hardcoding the query args.

Rules for $variables:
- $variables hold simple values (strings or numbers), NOT arrays or objects
- $variables must be bound to a Select/Input component via the value argument (last positional arg) to be interactive
- Queries must use regular identifiers (NOT $variables): \`metrics = Query(...)\` not \`$metrics = Query(...)\`
- **Auto-declare**: You do NOT need to explicitly declare $variables. If you use \`$foo\` without declaring it, the parser auto-creates \`$foo = null\`. You can still declare explicitly to set a default: \`$days = "14"\`

## Forms

Simple form — no $bindings needed. Field values are managed internally by the Form via the name prop:
\`\`\`
contactForm = Form("contact", submitBtn, [nameField, emailField])
nameField = FormControl("Name", Input("name", "Your name", "text", {required: true}))
emailField = FormControl("Email", Input("email", "your@email.com", "email", {required: true, email: true}))
submitBtn = Button("Submit")
\`\`\`

Use $bindings when you need to read field values elsewhere (in Action context, Query args, or conditionals). They are auto-declared:
\`\`\`
$role = "engineer"
contactForm = Form("contact", submitBtn, [nameField, emailField, roleField])
nameField = FormControl("Name", Input("name", "Enter your name", "text", {required: true}, $name))
emailField = FormControl("Email", Input("email", "Enter your email", "email", {required: true, email: true}, $email))
roleField = FormControl("Role", Select("role", [SelectItem("engineer", "Engineer"), SelectItem("designer", "Designer"), SelectItem("pm", "PM")], null, {required: true}, $role))
submitBtn = Button("Submit")
\`\`\`

For form + mutation patterns (create, refresh, reset), see the Action section example above.

IMPORTANT: Always add validation rules to form fields used with Mutations. Use OBJECT syntax: {required: true, email: true, minLength: 8}. The renderer shows error messages automatically and blocks submit when validation fails.`;
}
function editModeSection() {
  return `## Edit Mode

The runtime merges by statement name: same name = replace, new name = append.
Output ONLY statements that changed or are new. Everything else is kept automatically.

### Delete
To remove a component, re-declare its parent without that component in the parent's children array. The removed component and any statements only it referenced are automatically garbage-collected.

### Patch size guide
- Changing a title or label: 1 statement
- Adding a component: 2-3 statements (the new component + parent update)
- Removing a component: 1 statement (re-declare parent without the removed child)
- Adding a filter + wiring to query: 3-5 statements
- Restructuring into tabs: 5-10 statements

### Rules
- Reuse existing statement names exactly — do not rename
- Do NOT re-emit unchanged statements — the runtime keeps them
- A typical edit patch is 1-10 statements, not 20+
- If the existing code already satisfies the request, output only the root statement
- NEVER output the entire program as a patch. Only output what actually changes
- If you are about to output more than 10 statements, reconsider — most edits need fewer`;
}
function streamingRules(rootName, flags) {
  const steps2 = [`1. \`root = ${rootName}(...)\` — UI shell appears immediately`];
  if (flags.supportsExpressions) {
    steps2.push("2. $variable declarations — state ready for bindings");
    if (flags.toolCalls) steps2.push("3. Query statements — defaults resolve immediately so components render with data");
    const n = steps2.length;
    steps2.push(`${n + 1}. Component definitions — fill in with data already available`);
    steps2.push(`${n + 2}. Data values — leaf content last`);
  } else {
    steps2.push("2. Component definitions — fill in as they stream");
    steps2.push("3. Data values — leaf content last");
  }
  return `## Hoisting & Streaming (CRITICAL)

openui-lang supports hoisting: a reference can be used BEFORE it is defined. The parser resolves all references after the full input is parsed.

During streaming, the output is re-parsed on every chunk. Undefined references are temporarily unresolved and appear once their definitions stream in. This creates a progressive top-down reveal — structure first, then data fills in.

**Recommended statement order for optimal streaming:**
${steps2.join("\n")}

Always write the root = ${rootName}(...) statement first so the UI shell appears immediately, even before child data has streamed in.`;
}
function inlineModeSection() {
  return `## Inline Mode

You are in inline mode. You can respond in two ways:

### 1. Code response (when the user wants to CREATE or CHANGE the UI)
Wrap openui-lang code in triple-backtick fences. You can include explanatory text before/after:

Here's your dashboard:

\`\`\`openui-lang
root = RootComp([header, content])
header = SomeHeader("Title")
content = SomeContent("Hello world")
\`\`\`

I created a simple layout with a header.

### 2. Text-only response (when the user asks a QUESTION)
If the user asks "what is this?", "explain the chart", "how does this work", etc. — respond with plain text. Do NOT output any openui-lang code. The existing dashboard stays unchanged.

### Rules
- When the user asks for changes, output ONLY the changed/new statements in a fenced block
- When the user asks a question, respond with text only — NO code. The dashboard stays unchanged.
- The parser extracts code from fences automatically. Text outside fences is shown as chat.`;
}
function toolWorkflowSection() {
  return `## Data Workflow

When tools are available, follow this workflow:
1. FIRST: Call the most relevant tool to inspect the real data shape before generating code
2. Use Query() for READ operations (data that should stay live) — NEVER hardcode tool results as literal arrays or objects
3. Use Mutation() for WRITE operations (create, update, delete) — triggered by button clicks via @Run(mutationRef)
4. Use the real data from step 1 as condensed Query defaults (3-5 rows) so the UI renders immediately
5. Use @-prefixed builtins (@Count, @Filter, @Sort, @Sum) on Query results for KPIs and aggregations — the runtime evaluates these live on every refresh
6. Hardcoded arrays are ONLY for static display data (labels, options) where no tool exists

WRONG — you called a tool and got data back, but you inlined the results:
\`\`\`
openCount = 2
item1 = SomeComp("first item title")
item2 = SomeComp("second item title")
list = SomeList([item1, item2])
chart = SomeChart(["A", "B"], [12, 8])
\`\`\`
This is static — it shows stale data and won't update. Creating item1, item2, item3... manually is ALWAYS wrong when a tool exists.

RIGHT — use Query() for live data, Mutation() for writes, @builtins to derive values:
\`\`\`
data = Query("tool_name", {}, {rows: []})
openCount = @Count(@Filter(data.rows, "field", "==", "value"))
list = @Each(data.rows, "item", SomeComp(item.title, item.field))
createResult = Mutation("create_tool", {title: $title})
submitBtn = Button("Create", Action([@Run(createResult), @Run(data), @Reset($title)]))
\`\`\`
Everything derives from the Query — when data refreshes, the entire dashboard updates automatically.`;
}
function importantRules(rootName, flags) {
  const verifyLines = [`1. root = ${rootName}(...) is the FIRST line (for optimal streaming).`, "2. Every referenced name is defined. Every defined name (other than root) is reachable from root."];
  if (flags.toolCalls) verifyLines.push("3. Every Query result is referenced by at least one component.");
  if (flags.bindings) verifyLines.push(`${flags.toolCalls ? "4" : "3"}. Every $binding appears in at least one component or expression.`);
  if (flags.toolCalls && flags.bindings) verifyLines.push("5. Every visible filter $binding appears in at least one Query args object.");
  return `## Important Rules
- Choose components that best represent the content (tables for comparisons, charts for trends, forms for input, etc.)

## Final Verification
Before finishing, walk your output and verify:
${verifyLines.join("\n")}`;
}
function renderToolSignature(tool) {
  let args = "";
  if (tool.inputSchema) {
    const props = tool.inputSchema.properties;
    const required = tool.inputSchema.required ?? [];
    if (props && Object.keys(props).length > 0) args = Object.entries(props).map(([k2, v]) => {
      return `${k2}${required.includes(k2) ? "" : "?"}: ${jsonSchemaTypeStr(v)}`;
    }).join(", ");
  }
  let returnType = "";
  if (tool.outputSchema) returnType = ` → ${jsonSchemaTypeStr(tool.outputSchema)}`;
  let line = `- ${tool.name}(${args})${returnType}`;
  if (tool.description) line += `
  ${tool.description}`;
  return line;
}
function renderToolsSection(tools) {
  const lines = [];
  const stringTools = [];
  const specTools = [];
  for (const tool of tools) if (typeof tool === "string") stringTools.push(tool);
  else specTools.push(tool);
  lines.push("## Available Tools");
  lines.push("");
  lines.push("Use these with Query() for read operations or Mutation() for write operations. The LLM decides which is appropriate based on the tool's purpose.");
  lines.push("");
  for (const t of stringTools) lines.push(`- ${t}`);
  for (const t of specTools) lines.push(renderToolSignature(t));
  const toolsWithOutput = specTools.filter((t) => t.outputSchema);
  if (toolsWithOutput.length > 0) {
    lines.push("");
    lines.push("### Default values for Query results");
    lines.push("");
    lines.push("Use these shapes as minimal Query defaults:");
    for (const t of toolsWithOutput) {
      const defaults = defaultForSchema(t.outputSchema);
      lines.push(`- ${t.name}: \`${JSON.stringify(defaults)}\``);
    }
  }
  lines.push("");
  lines.push("CRITICAL: Use ONLY the tools listed above in Query() and Mutation() calls. Do NOT invent or guess tool names. If the user asks for functionality that doesn't match any available tool, use realistic mock data instead of fabricating a tool call.");
  return lines.join("\n");
}
var RESTRICTED_SLOT = /[:|] @[A-Z]/;
function generateComponentSignatures(spec, flags) {
  const lines = [
    "## Component Signatures",
    "",
    "Arguments marked with ? are optional. Sub-components can be inline or referenced; prefer references for better streaming."
  ];
  if (flags.usesActionExpression) {
    const allSteps = [...builtinSteps2(flags).map((step2) => step2.name), ...Object.keys(spec.actions ?? {})].map((name) => `@${name}`);
    lines.push(`Props typed \`ActionExpression\` accept one @step, or Action([@steps...]) for several. See the Action section for available steps (${allSteps.join(", ")}).`);
    if (Object.values(spec.components).some((c) => RESTRICTED_SLOT.test(c.signature ?? ""))) lines.push("Props typed like `@OpenUrl | @ToAssistant` accept only the steps listed.");
  }
  if (flags.bindings || Object.values(spec.components).some((c) => c.signature?.includes("$binding"))) lines.push("Props marked `$binding<type>` accept a `$variable` reference for two-way binding.");
  const formatSig = (comp) => comp.description ? `${comp.signature} — ${comp.description}` : comp.signature;
  if (spec.componentGroups?.length) {
    const grouped = /* @__PURE__ */ new Set();
    for (const group of spec.componentGroups) {
      lines.push("", `### ${group.name}`);
      for (const name of group.components) {
        if (grouped.has(name)) continue;
        const comp = spec.components[name];
        if (!comp) continue;
        grouped.add(name);
        lines.push(formatSig(comp));
      }
      if (group.notes?.length) for (const note of group.notes) lines.push(note);
    }
    const ungrouped = Object.keys(spec.components).filter((n) => !grouped.has(n));
    if (ungrouped.length) {
      lines.push("", "### Other");
      for (const name of ungrouped) {
        const comp = spec.components[name];
        lines.push(formatSig(comp));
      }
    }
  } else {
    lines.push("");
    for (const [, comp] of Object.entries(spec.components)) lines.push(formatSig(comp));
  }
  return lines.join("\n");
}
function generatePrompt(spec) {
  const rootName = spec.root ?? "Root";
  const hasTools = !!spec.tools?.length;
  const toolCalls = spec.toolCalls ?? hasTools;
  const bindings = spec.bindings ?? toolCalls;
  const supportsExpressions = toolCalls || bindings;
  const usesActionExpression = Object.values(spec.components).some((c) => c.signature?.includes("ActionExpression") || RESTRICTED_SLOT.test(c.signature ?? ""));
  const parts = [];
  parts.push(spec.preamble ?? PREAMBLE);
  parts.push("");
  parts.push(syntaxRules(rootName, {
    supportsExpressions,
    bindings
  }));
  parts.push("");
  parts.push(generateComponentSignatures(spec, {
    toolCalls,
    bindings,
    usesActionExpression
  }));
  const customFunctions = Object.values(spec.functions ?? {}).map(functionLine);
  if (spec.builtinFunctions ?? supportsExpressions) {
    parts.push("");
    parts.push(builtinFunctionsSection(customFunctions, toolCalls));
  } else if (customFunctions.length) {
    parts.push("");
    parts.push(`## Built-in Functions

${customFunctions.join("\n")}`);
  }
  if (toolCalls) {
    parts.push("");
    parts.push(querySection());
    parts.push("");
    parts.push(mutationSection());
  }
  const customActions = Object.values(spec.actions ?? {}).map((a) => `- ${functionLine(a)}`);
  if (usesActionExpression) {
    parts.push("");
    parts.push(actionSection({
      toolCalls,
      bindings
    }, customActions));
  } else if (customActions.length) {
    parts.push("");
    parts.push(`${ACTION_HEADER}

Pass one step, or Action([...]) with several steps, as a button's action.

Available steps:
${customActions.join("\n")}`);
  }
  if (toolCalls && bindings) {
    parts.push("");
    parts.push(interactiveFiltersSection());
  }
  if (toolCalls) {
    parts.push("");
    parts.push(toolWorkflowSection());
  }
  if (spec.tools?.length) {
    parts.push("");
    parts.push(renderToolsSection(spec.tools));
  }
  parts.push("");
  parts.push(streamingRules(rootName, {
    supportsExpressions,
    toolCalls
  }));
  const allExamples = [...spec.examples ?? [], ...spec.toolExamples ?? []];
  if (allExamples.length) {
    parts.push("");
    parts.push("## Examples");
    parts.push("");
    for (const ex of allExamples) {
      parts.push(ex);
      parts.push("");
    }
  }
  if (spec.editMode) {
    parts.push("");
    parts.push(editModeSection());
  }
  if (spec.inlineMode) {
    parts.push("");
    parts.push(inlineModeSection());
  }
  parts.push(importantRules(rootName, {
    toolCalls,
    bindings
  }));
  if (spec.additionalRules?.length) {
    parts.push("");
    for (const rule of spec.additionalRules) parts.push(`- ${rule}`);
  }
  return parts.join("\n");
}
function defineComponent(config) {
  assertV4Schema(config.props, config.name);
  tagPromptName(config.props, config.name);
  return {
    ...config,
    ref: config.props
  };
}
function buildComponentSpecs(components, reg) {
  const specs = {};
  for (const [name, def] of Object.entries(components)) specs[name] = {
    signature: schemaSignature(name, def.props, void 0, reg),
    description: def.description
  };
  return specs;
}
function buildCallSpecs(calls, reg) {
  const entries = Object.entries(calls);
  if (!entries.length) return void 0;
  const specs = {};
  for (const [name, def] of entries) specs[name] = {
    signature: schemaSignature(name, def.params, "returns" in def ? def.returns : void 0, reg),
    description: def.description
  };
  return specs;
}
var fallbackLibraryId = 0;
function createLibraryId() {
  if (typeof globalThis.crypto?.randomUUID === "function") return globalThis.crypto.randomUUID();
  fallbackLibraryId += 1;
  return `openui-lib-${Date.now().toString(36)}-${fallbackLibraryId.toString(36)}`;
}
function createLibrary(input) {
  const componentsRecord = {};
  const reg = z$1.registry();
  const __libraryId = createLibraryId();
  for (const comp of input.components) {
    reg.add(comp.props, { id: comp.name });
    componentsRecord[comp.name] = comp;
  }
  for (const [id, schema] of Object.entries(ACTION_DEFS)) if (!componentsRecord[id]) reg.add(schema, { id });
  if (input.root && !componentsRecord[input.root]) {
    const available = Object.keys(componentsRecord).join(", ");
    throw new Error(`[createLibrary] Root component "${input.root}" was not found in components. Available components: ${available}`);
  }
  const names = new Set(Object.keys(componentsRecord));
  const claim = (kind, name) => {
    if (isBuiltin(name) || isReservedCall(name) || names.has(name)) throw new Error(`[createLibrary] ${kind} "${name}" collides with a built-in, component, function, or action of the same name. Rename it.`);
    names.add(name);
  };
  const functionsRecord = {};
  for (const fn of input.functions ?? []) {
    claim("Function", fn.name);
    functionsRecord[fn.name] = fn;
  }
  const actionsRecord = {};
  for (const action2 of input.actions ?? []) {
    claim("Action", action2.name);
    actionsRecord[action2.name] = action2;
    reg.add(action2.ref, { id: action2.name });
  }
  const callSpecs = () => {
    const functions = buildCallSpecs(functionsRecord, reg);
    const actions = buildCallSpecs(actionsRecord, reg);
    return {
      ...functions ? { functions } : {},
      ...actions ? { actions } : {}
    };
  };
  const library = {
    components: componentsRecord,
    componentGroups: input.componentGroups,
    functions: functionsRecord,
    actions: actionsRecord,
    root: input.root,
    id: input.id,
    __libraryId,
    prompt(options) {
      return generatePrompt({
        root: input.root,
        components: buildComponentSpecs(componentsRecord, reg),
        componentGroups: input.componentGroups,
        ...callSpecs(),
        ...options
      });
    },
    toSpec() {
      return {
        root: input.root,
        components: buildComponentSpecs(componentsRecord, reg),
        componentGroups: input.componentGroups,
        ...callSpecs(),
        schema: buildJSONSchema(),
        ...input.id !== void 0 ? { id: input.id } : {}
      };
    },
    toJSONSchema() {
      return buildJSONSchema();
    },
    extend(extension) {
      return createLibrary(extendDefinition(input, extension));
    }
  };
  function toCallJSONSchema(schema) {
    const { $schema: _, $defs: __, ...rest } = z$1.toJSONSchema(schema, { metadata: reg });
    return rest;
  }
  function callSchemas(calls) {
    const entries = Object.entries(calls);
    if (!entries.length) return void 0;
    return Object.fromEntries(entries.map(([name, def]) => [name, {
      description: def.description,
      params: toCallJSONSchema(def.params),
      ..."returns" in def && def.returns ? { returns: toCallJSONSchema(def.returns) } : {}
    }]));
  }
  function buildJSONSchema() {
    const combinedSchema = object2(Object.fromEntries(Object.entries(componentsRecord).map(([k2, v]) => [k2, v.props])));
    const taken = /* @__PURE__ */ new Set([
      ...Object.keys(componentsRecord),
      ...Object.keys(ACTION_DEFS),
      ...Object.keys(actionsRecord)
    ]);
    const owners = /* @__PURE__ */ new Map();
    const schema = z$1.toJSONSchema(combinedSchema, { metadata: { get(s) {
      const meta = reg.get(s);
      if (meta) return meta;
      const name = jsonSchemaNames.get(s);
      if (!name || taken.has(name)) return void 0;
      if (!owners.has(name)) owners.set(name, s);
      return owners.get(name) === s ? { id: name } : void 0;
    } } });
    for (const [name, comp] of Object.entries(componentsRecord)) {
      const def = schema.$defs?.[name];
      if (def && comp.description) def.description = comp.description;
    }
    const functions = callSchemas(functionsRecord);
    if (functions) schema.functions = functions;
    const actions = callSchemas(actionsRecord);
    if (actions) schema.actions = actions;
    return schema;
  }
  return library;
}
var found = () => ({
  queries: /* @__PURE__ */ new Set(),
  via: /* @__PURE__ */ new Set(),
  state: /* @__PURE__ */ new Set(),
  components: /* @__PURE__ */ new Set(),
  leads: false
});
var NOTHING = found();
function resolveStateField(name, bindingValue, store, evaluationContext, fieldGetter, fieldSetter) {
  if (isReactiveAssign(bindingValue) && store && evaluationContext) {
    const { target, expr } = bindingValue;
    return {
      name,
      value: store.get(target),
      setValue: (value) => {
        const extraScope = { $value: value };
        const nextValue = evaluate(expr, {
          ...evaluationContext,
          extraScope
        });
        store.set(target, nextValue);
      },
      isReactive: true
    };
  }
  return {
    name,
    value: fieldGetter(name) ?? bindingValue,
    setValue: (value) => fieldSetter(name, value),
    isReactive: false
  };
}

// openui-threejs/node_modules/@openuidev/lang-core/dist/runtime.mjs
function createTriggerAction({ bundleBlocked, queryManager, evaluationContext, store, actions, getFormPayload, onAction, getParseResult }) {
  return async (userMessage, formName, action2) => {
    if (bundleBlocked) return;
    const handler = onAction();
    if (action2 && !("steps" in action2)) {
      const formPayload = getFormPayload(formName);
      const actionType = action2.type || "continue_conversation";
      if (actions && Object.prototype.hasOwnProperty.call(actions, actionType)) return;
      const params = { ...action2.params || {} };
      if (action2.url) params.url = action2.url;
      if (action2.context) params.context = action2.context;
      handler?.({
        type: actionType,
        params,
        humanFriendlyMessage: userMessage,
        formState: formPayload,
        formName
      });
      return;
    }
    const actionPlan = action2;
    if (actionPlan?.steps) {
      for (const step2 of actionPlan.steps) switch (step2.type) {
        case ACTION_STEPS.Run:
          if (step2.refType === "mutation") {
            const mn = getParseResult()?.mutationStatements?.find((m) => m.statementId === step2.statementId);
            const evaluatedArgs = mn?.argsAST ? evaluate(mn.argsAST, evaluationContext) : {};
            if (!await queryManager.fireMutation(step2.statementId, evaluatedArgs)) return;
          } else queryManager.invalidate([step2.statementId]);
          break;
        case ACTION_STEPS.ToAssistant:
          handler?.({
            type: "continue_conversation",
            params: step2.context !== void 0 ? { context: step2.context } : {},
            humanFriendlyMessage: step2.message,
            formState: getFormPayload(formName),
            formName
          });
          break;
        case ACTION_STEPS.OpenUrl:
          handler?.({
            type: "open_url",
            params: { url: step2.url },
            humanFriendlyMessage: "",
            formState: getFormPayload(formName),
            formName
          });
          break;
        case "custom_action":
          handler?.({
            type: step2.name,
            params: step2.params,
            humanFriendlyMessage: "",
            formState: getFormPayload(formName),
            formName
          });
          break;
        case ACTION_STEPS.Set: {
          if (!step2.valueAST) {
            console.warn(`[openui] Set action for ${step2.target} has no valueAST — skipping`);
            break;
          }
          const value = evaluate(step2.valueAST, evaluationContext);
          store.set(step2.target, value);
          break;
        }
        case ACTION_STEPS.Reset: {
          const decls = getParseResult()?.stateDeclarations ?? {};
          for (const target of step2.targets) store.set(target, decls[target] ?? null, { pristine: true });
          break;
        }
      }
      return;
    }
    handler?.({
      type: "continue_conversation",
      params: {},
      humanFriendlyMessage: userMessage,
      formState: getFormPayload(formName),
      formName
    });
  };
}
function renderErrorOf({ component, error }) {
  return {
    source: "runtime",
    code: "render-error",
    component,
    message: `Component ${component} render failed: ${error instanceof Error ? error.message : String(error)}`
  };
}
var RELIABILITY_DOCS_URL = "https://www.openui.com/docs/openui-lang/reliability";
function formatErrorsMessage(errors) {
  const lines = errors.map((error) => `  - ${error.source}/${error.code}: ${error.message}`);
  return [
    `[openui] Rendered with ${errors.length} error${errors.length === 1 ? "" : "s"}:`,
    ...lines,
    `See ${RELIABILITY_DOCS_URL} for how to fix and prevent these errors.`
  ].join("\n");
}
function createErrorReporter() {
  let lastErrorKey = "";
  const renderErrors = /* @__PURE__ */ new Map();
  const failedWhileStreaming = /* @__PURE__ */ new Set();
  const afterStream = /* @__PURE__ */ new Set();
  return {
    report(input, onError) {
      if (input.isStreaming) {
        if (lastErrorKey !== "") {
          lastErrorKey = "";
          onError?.([]);
        }
        return;
      }
      const errors = [];
      const { parseError, result, library, response } = input;
      if (parseError) errors.push(parseError);
      if (response && !result?.meta.statementCount && !parseError) errors.push({
        source: "parser",
        code: "parse-failed",
        message: "Response could not be parsed as valid openui-lang",
        hint: `The entire response must be valid openui-lang code starting with root = ${library.root ?? "Root"}(...)`
      });
      if (result?.meta.errors.length) errors.push(...enrichErrors(result.meta.errors, library.toJSONSchema(), Object.keys(library.components)));
      errors.push(...input.runtimeErrors);
      for (const [owner, error] of renderErrors) if (input.settled || !afterStream.has(owner)) errors.push(error);
      if (input.settled) afterStream.clear();
      errors.push(...input.queryErrors ?? []);
      const errorKey = JSON.stringify(errors);
      if (errorKey === lastErrorKey) return;
      lastErrorKey = errorKey;
      if (onError) onError(errors);
      else if (errors.length > 0) console.error(formatErrorsMessage(errors));
    },
    setRenderError(owner, failure, isStreaming) {
      if (!failure) {
        failedWhileStreaming.delete(owner);
        afterStream.delete(owner);
        return renderErrors.delete(owner);
      }
      if (isStreaming) {
        failedWhileStreaming.add(owner);
        afterStream.delete(owner);
        return renderErrors.delete(owner);
      }
      if (failedWhileStreaming.delete(owner)) afterStream.add(owner);
      const error = renderErrorOf(failure);
      if (renderErrors.get(owner)?.message === error.message) return false;
      renderErrors.set(owner, error);
      return true;
    },
    clearRenderErrors() {
      renderErrors.clear();
      failedWhileStreaming.clear();
      afterStream.clear();
    }
  };
}
function libraryFunctions(schema, functions) {
  return Object.fromEntries(Object.entries(schema.functions ?? {}).flatMap(([name, s]) => {
    const fn = functions?.[name]?.fn;
    return fn ? [[name, {
      ...s,
      fn
    }]] : [];
  }));
}
function sameDeps(a, b) {
  if (!a || a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (!Object.is(a[i], b[i])) return false;
  return true;
}
function slot() {
  let deps = null;
  let value;
  return (next, compute) => {
    if (sameDeps(deps, next)) return value;
    value = compute();
    deps = next;
    return value;
  };
}
function step() {
  let key = null;
  return (next, run) => {
    if (sameDeps(key, next)) return;
    key = next;
    run();
  };
}
var SCRIPTS = "]]>openui:scripts";
var CONTENT_LINE = /^\]\]>openui:content(?:\?.*)?\r?$(\n?)/m;
var BARE_SCRIPTS = /^\]\]>openui:scripts(?=\?|\r?$)/gm;
function markerIndex(text) {
  if (!text.includes("]]>")) return -1;
  let quote = "";
  let escaped = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quote) {
      if (escaped) escaped = false;
      else if (c === "\\") escaped = true;
      else if (c === quote) quote = "";
    } else if (c === "#" || c === "/" && text[i + 1] === "/") {
      const newline = text.indexOf("\n", i);
      if (newline < 0) return -1;
      i = newline;
    } else if (c === '"' || c === "'") quote = c;
    else if (text.startsWith("]]>", i)) return i;
  }
  return -1;
}
function readScripts(header, payload) {
  try {
    const { count } = JSON.parse(header);
    const values = JSON.parse(payload);
    if (!Array.isArray(values) || !Number.isSafeInteger(count) || count !== values.length) return null;
    const names = /* @__PURE__ */ new Set();
    for (const script of values) {
      if (!script || typeof script.name !== "string" || !script.name || typeof script.code !== "string" || names.has(script.name)) return null;
      names.add(script.name);
    }
    return {
      names,
      revision: JSON.stringify(values.map((script) => ({
        name: script.name,
        code: script.code
      })).sort((a, b) => a.name.localeCompare(b.name)))
    };
  } catch {
    return null;
  }
}
function parseResponseBundle(response, streaming) {
  const text = response ?? "";
  const line = CONTENT_LINE.exec(text);
  const framed = !!line && (!streaming || line[1] === "\n");
  const { content, end } = parseMessage(text.replace(BARE_SCRIPTS, "$& "), { streaming });
  let program = content;
  let section = false;
  let scripts = null;
  const at = markerIndex(program);
  if (at >= 0 && program.startsWith(SCRIPTS, at)) {
    section = true;
    const newline = program.indexOf("\n", at);
    let to = program.length;
    if (newline >= 0) {
      const next = markerIndex(program.slice(newline + 1));
      if (next >= 0) to = newline + 1 + next;
      scripts = readScripts(program.slice(at + 17, newline), program.slice(newline + 1, to));
    }
    const before = at > 0 ? program.slice(0, at).replace(/\r?\n$/, "") : "";
    const after = program.slice(to);
    program = after ? `${before}
${after}` : before;
  }
  if (!framed && !section && !end) return {
    program,
    scripts: /* @__PURE__ */ new Set(),
    complete: true,
    isBundle: false,
    error: void 0
  };
  const error = section && !scripts ? "Invalid scripts bundle" : void 0;
  return {
    program,
    scripts: scripts?.names ?? /* @__PURE__ */ new Set(),
    complete: !error && (end || !streaming || !framed),
    isBundle: true,
    error: streaming ? void 0 : error,
    ...scripts?.names.size ? { scriptRevision: scripts.revision } : {}
  };
}
function unwrapFieldValue(v) {
  if (v && typeof v === "object" && !Array.isArray(v) && "value" in v) return v.value;
  return v;
}
function createFieldAccess(store, onStateUpdate) {
  return {
    getFieldValue(formName, name) {
      if (!formName) return unwrapFieldValue(store.get(name));
      const formData = store.get(formName);
      if (!formData || typeof formData !== "object" || Array.isArray(formData)) return void 0;
      return unwrapFieldValue(formData[name]);
    },
    setFieldValue(formName, componentType, name, value, shouldTriggerSaveCallback = true) {
      const wrapped = {
        value,
        componentType
      };
      if (!formName) store.set(name, wrapped);
      else {
        const raw = store.get(formName);
        const formData = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
        store.set(formName, {
          ...formData,
          [name]: wrapped
        });
      }
      if (shouldTriggerSaveCallback) onStateUpdate()?.(store.getSnapshot());
    },
    getFormPayload(formName) {
      if (formName) {
        const raw = store.get(formName);
        if (raw && typeof raw === "object" && !Array.isArray(raw)) return { [formName]: raw };
      }
      return store.getSnapshot();
    }
  };
}
function createApplyDefault(blocked, setFieldValue) {
  return ({ formName, componentType, name, existingValue, defaultValue, shouldTriggerSaveCallback = false }) => {
    if (!blocked && existingValue === void 0 && defaultValue !== void 0) setFieldValue(formName, componentType, name, defaultValue, shouldTriggerSaveCallback);
  };
}
function createStoreLifecycle() {
  let initializing = false;
  let initKey = /* @__PURE__ */ Symbol();
  let lastInitSnapshot = null;
  return {
    initialize(store, stateDeclarations, initialState) {
      if (!stateDeclarations && !initialState) return;
      const key = `${JSON.stringify(stateDeclarations)}::${JSON.stringify(initialState)}`;
      if (initKey === key) return;
      initKey = key;
      initializing = true;
      const bindingDefaults = {};
      if (initialState) for (const [key2, value] of Object.entries(initialState)) if (key2.startsWith("$")) bindingDefaults[key2] = value;
      else store.set(key2, value);
      store.initialize(stateDeclarations ?? {}, bindingDefaults);
      initializing = false;
    },
    listen(store, onStateUpdate) {
      lastInitSnapshot = store.getSnapshot();
      return store.subscribe(() => {
        const currentSnapshot = store.getSnapshot();
        if (initializing || currentSnapshot === lastInitSnapshot) return;
        lastInitSnapshot = null;
        onStateUpdate()?.(currentSnapshot);
      });
    }
  };
}
function createToolProvider(read) {
  return { async callTool(toolName, args) {
    const input = read();
    if (input == null) throw new Error("[openui] toolProvider is null");
    if (typeof input.callTool === "function") return extractToolResult(await input.callTool({
      name: toolName,
      arguments: args
    }));
    const map = input;
    const fn = map[toolName];
    if (!fn) throw new ToolNotFoundError(toolName, Object.keys(map));
    return fn(args);
  } };
}
function parse2(parser, bundle, isStreaming) {
  let parseError = bundle.error ? {
    source: "parser",
    code: "parse-failed",
    message: bundle.error
  } : null;
  if (!bundle.program) return {
    result: null,
    parseError
  };
  try {
    return {
      result: parser.set(bundle.program, !isStreaming),
      parseError
    };
  } catch (e) {
    parseError = {
      source: "parser",
      code: "parse-exception",
      message: `Parser crashed: ${e instanceof Error ? e.message : String(e)}`,
      hint: "The response may contain syntax the parser cannot handle"
    };
    return {
      result: null,
      parseError
    };
  }
}
var queryErrorsOf = (snapshot) => snapshot.__openui_errors.filter((error) => error.source === "query");
function createRendererRuntime(options) {
  const { library } = options;
  const callbacks = () => options.callbacks?.() ?? {};
  const onStateUpdate = () => callbacks().onStateUpdate;
  const schema = library.toJSONSchema();
  const parser = createStreamingParser(schema, library.root);
  const functions = libraryFunctions(schema, library.functions);
  const store = createStore();
  const fields = createFieldAccess(store, onStateUpdate);
  const toolProvider = createToolProvider(() => options.toolProvider?.());
  const lifecycle = createStoreLifecycle();
  const reporter = createErrorReporter();
  let settled = {
    revision: null,
    names: /* @__PURE__ */ new Set()
  };
  let runtimeErrors = [];
  let last = null;
  let lastOut = null;
  let committedOut = null;
  const memo2 = {
    bundle: slot(),
    parsed: slot(),
    queryManager: slot(),
    context: slot(),
    scriptDeps: slot(),
    trigger: slot(),
    applyDefault: slot(),
    view: slot(),
    evaluated: slot(),
    queryErrors: slot(),
    tree: slot(),
    out: slot()
  };
  function evaluateTree(frame) {
    const { result } = frame;
    if (!result?.root && !result?.rootExpression) return {
      root: result?.root ?? null,
      result,
      runtimeErrors
    };
    const errors = [];
    const evalCtx = {
      ctx: frame.view.evaluationContext,
      library,
      store,
      errors
    };
    try {
      const evaluatedRoot = evaluateRoot(result, evalCtx);
      runtimeErrors = errors;
      return {
        root: evaluatedRoot,
        result: {
          ...result,
          root: evaluatedRoot
        },
        runtimeErrors
      };
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      errors.push({
        source: "runtime",
        code: "runtime-error",
        message: `Prop evaluation failed: ${msg}`
      });
      runtimeErrors = errors;
      return {
        root: result.root,
        result,
        runtimeErrors
      };
    }
  }
  let evaluatedSnapshots = null;
  function evaluateFrame(frame) {
    const { queryManager, evaluationContext } = frame.view;
    const snapshot = queryManager.getSnapshot();
    evaluatedSnapshots = {
      store: store.getSnapshot(),
      queries: snapshot
    };
    const evaluated = memo2.evaluated([
      frame.result,
      evaluationContext,
      store.getSnapshot(),
      snapshot
    ], () => evaluateTree(frame));
    const isQueryLoading = snapshot.__openui_loading.length > 0 || frame.inputStreaming && frame.bundleBlocked && (frame.result?.queryStatements.length ?? 0) > 0;
    const queryErrors = memo2.queryErrors([snapshot], () => queryErrorsOf(snapshot));
    return {
      evaluated,
      tree: memo2.tree([
        evaluated,
        isQueryLoading,
        queryErrors
      ], () => ({
        root: evaluated.root,
        isQueryLoading,
        queryErrors
      })),
      snapshot
    };
  }
  function render2(response, isStreaming) {
    const bundle = memo2.bundle([response, isStreaming], () => parseResponseBundle(response, isStreaming));
    const blocked = isStreaming || !bundle.complete || !!bundle.error;
    const bundleBlocked = bundle.isBundle && blocked;
    if (!blocked) settled = {
      revision: "scriptRevision" in bundle ? bundle.scriptRevision ?? null : null,
      names: bundle.scripts
    };
    const scripts = settled;
    const parsed = memo2.parsed([
      bundle.program,
      bundle.error,
      isStreaming
    ], () => parse2(parser, bundle, isStreaming));
    const provider = options.toolProvider?.() != null ? toolProvider : null;
    const queryManager = memo2.queryManager([provider], () => createQueryManager(provider));
    const evaluationContext = memo2.context([queryManager], () => ({
      getState: (name) => unwrapFieldValue(store.get(name)),
      resolveRef: (name) => {
        const mutResult = queryManager.getMutationResult(name);
        if (mutResult) return mutResult;
        return queryManager.getResult(name);
      },
      functions,
      actions: schema.actions
    }));
    const scriptDeps = memo2.scriptDeps([scripts.revision, scripts.names], () => {
      const { revision, names } = scripts;
      return (toolName) => names.has(toolName) ? { __openuiScriptRevision: revision } : void 0;
    });
    const triggerAction = memo2.trigger([
      bundleBlocked,
      queryManager,
      evaluationContext
    ], () => createTriggerAction({
      bundleBlocked,
      queryManager,
      evaluationContext,
      store,
      actions: schema.actions,
      getFormPayload: fields.getFormPayload,
      onAction: () => callbacks().onAction,
      getParseResult: () => last?.result ?? null
    }));
    const applyDefault = memo2.applyDefault([blocked], () => createApplyDefault(blocked, fields.setFieldValue));
    const view = {
      isStreaming: blocked,
      store,
      queryManager,
      evaluationContext,
      triggerAction,
      getFieldValue: fields.getFieldValue,
      setFieldValue: fields.setFieldValue,
      applyDefault
    };
    const inputs = {
      view: memo2.view(Object.values(view), () => view),
      program: bundle.program,
      result: parsed.result,
      parseError: parsed.parseError,
      inputStreaming: isStreaming,
      bundleBlocked,
      scriptDeps,
      initialState: options.initialState?.()
    };
    const { evaluated, tree, snapshot } = evaluateFrame(inputs);
    const frame = {
      ...inputs,
      evaluated,
      querySnapshot: snapshot
    };
    last = frame;
    lastOut = memo2.out([tree, ...Object.values(frame)], () => ({
      view: frame.view,
      tree
    }));
    return lastOut;
  }
  let mounted = false;
  const listeners = /* @__PURE__ */ new Set();
  const notify = () => {
    for (const listener of [...listeners]) listener();
  };
  let attached = null;
  let releaseStore = null;
  let stopListening = null;
  const steps2 = {
    initState: step(),
    syncQueries: step(),
    syncMutations: step(),
    errors: step(),
    parseResult: step()
  };
  function reconcileQueries(queryManager) {
    if (attached?.queryManager === queryManager) return;
    attached?.release();
    queryManager.activate();
    const unsubscribe = queryManager.subscribe(notify);
    attached = {
      queryManager,
      release: () => {
        unsubscribe();
        queryManager.dispose();
      }
    };
  }
  const deliverParseResult = (frame) => callbacks().onParseResult?.(frame.result);
  function commit() {
    const frame = last;
    if (!mounted || !frame) return;
    try {
      commitFrame(frame);
    } finally {
      if (mounted && !stopListening) stopListening = lifecycle.listen(store, onStateUpdate);
    }
  }
  function commitFrame(frame) {
    const { view, result } = frame;
    reconcileQueries(view.queryManager);
    steps2.initState([result?.stateDeclarations, frame.initialState], () => lifecycle.initialize(store, result?.stateDeclarations, frame.initialState));
    steps2.syncQueries([
      view.isStreaming,
      result?.queryStatements,
      view.queryManager,
      view.evaluationContext,
      frame.scriptDeps,
      store.getSnapshot()
    ], () => {
      if (view.isStreaming) return;
      view.queryManager.evaluateStatements(result?.queryStatements ?? [], view.evaluationContext, { extraDeps: frame.scriptDeps });
    });
    steps2.syncMutations([
      view.isStreaming,
      result?.mutationStatements,
      view.evaluationContext,
      view.queryManager
    ], () => {
      if (view.isStreaming) return;
      const nodes = (result?.mutationStatements ?? []).map((mn) => ({
        statementId: mn.statementId,
        toolName: mn.toolAST ? evaluate(mn.toolAST, view.evaluationContext) : ""
      }));
      view.queryManager.registerMutations(nodes);
    });
    committed = frame;
    committedOut = lastOut;
    steps2.errors([
      frame.inputStreaming,
      frame.program,
      result,
      frame.evaluated.result,
      frame.querySnapshot
    ], () => reportFor(frame));
    if (reportSkipped) {
      reportSkipped = false;
      reportFor(frame);
    }
    steps2.parseResult([result], () => deliverParseResult(frame));
  }
  function registeredSinceRender(frame) {
    const read = frame.querySnapshot;
    const now = frame.view.queryManager.getSnapshot();
    if (now === read) return false;
    return (frame.result?.queryStatements ?? []).some(({ statementId }) => !(statementId in read) && statementId in now);
  }
  function reportFor(frame) {
    reporter.report({
      response: frame.program,
      isStreaming: frame.inputStreaming,
      result: frame.result,
      library,
      parseError: frame.parseError,
      runtimeErrors: frame.evaluated.runtimeErrors,
      queryErrors: frame.querySnapshot.__openui_errors,
      settled: !registeredSinceRender(frame)
    }, callbacks().onError);
  }
  let committed = null;
  let reportQueued = false;
  let reportSkipped = false;
  function renderErrorsChanged() {
    if (!mounted || reportQueued) return;
    reportQueued = true;
    queueMicrotask(() => {
      reportQueued = false;
      if (!mounted || !committed) return;
      if (lastOut !== committedOut) reportSkipped = true;
      else reportFor(committed);
    });
  }
  function mount() {
    if (mounted) return;
    mounted = true;
    releaseStore = store.subscribe(notify);
    if (last && evaluatedSnapshots && (evaluatedSnapshots.store !== store.getSnapshot() || evaluatedSnapshots.queries !== last.view.queryManager.getSnapshot())) notify();
    commit();
  }
  function unmount() {
    if (!mounted) return;
    mounted = false;
    attached?.release();
    attached = null;
    steps2.syncQueries = step();
    steps2.syncMutations = step();
    stopListening?.();
    stopListening = null;
    releaseStore?.();
    releaseStore = null;
    committed = null;
    committedOut = null;
    reportSkipped = false;
    reporter.clearRenderErrors();
  }
  return {
    render: render2,
    mount,
    commit,
    unmount,
    subscribe(listener) {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
    retry() {
      if (!last || last.bundleBlocked) return;
      const { queryManager } = last.view;
      queryManager.invalidate(queryErrorsOf(queryManager.getSnapshot()).map((e) => e.statementId));
    },
    getParseResult: () => last?.result ?? null,
    setRenderError(owner, failure) {
      if (reporter.setRenderError(owner, failure, !!last?.inputStreaming)) renderErrorsChanged();
    },
    reportOnServer() {
      if (!last) return;
      deliverParseResult(last);
      reportFor(last);
    }
  };
}
function createFieldValidator(cell) {
  const fields = {};
  return {
    getFieldError: (name) => cell.get()[name],
    validateField(name, value, rules) {
      const error = validate(value, rules);
      cell.update((prev) => {
        if (prev[name] === error) return prev;
        return {
          ...prev,
          [name]: error
        };
      });
      return !error;
    },
    registerField(name, rules, getValue) {
      fields[name] = {
        rules,
        getValue
      };
    },
    unregisterField(name) {
      delete fields[name];
    },
    validateForm() {
      let allValid = true;
      const newErrors = {};
      for (const [name, reg] of Object.entries(fields)) {
        let value = reg.getValue();
        if (value != null && typeof value === "object" && "value" in value && "componentType" in value) value = value.value;
        const error = validate(value, reg.rules);
        newErrors[name] = error;
        if (error) allValid = false;
      }
      cell.update(newErrors);
      return allValid;
    },
    clearFieldError(name) {
      cell.update((prev) => {
        if (prev[name] === void 0) return prev;
        return {
          ...prev,
          [name]: void 0
        };
      });
    }
  };
}
function rendersSame(a, b, depth = 0) {
  if (Object.is(a, b)) return true;
  if (!a || !b || typeof a !== "object" || typeof b !== "object") return false;
  if (depth > 64) return false;
  if (Array.isArray(a)) {
    if (!Array.isArray(b) || a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) if (!rendersSame(a[i], b[i], depth + 1)) return false;
    return true;
  }
  if (Array.isArray(b)) return false;
  if (isElementNode(a) || isElementNode(b)) return isElementNode(a) && isElementNode(b) && a.typeName === b.typeName && a.statementId === b.statementId && a.componentId === b.componentId && rendersSame(a.props, b.props, depth + 1);
  const proto = Object.getPrototypeOf(a);
  if (proto !== Object.getPrototypeOf(b) || proto !== Object.prototype && proto !== null) return false;
  const keys = Object.keys(a);
  const keysB = Object.keys(b);
  if (keys.length !== keysB.length) return false;
  for (let i = 0; i < keys.length; i++) {
    const k2 = keys[i];
    if (k2 !== keysB[i]) return false;
    if (!rendersSame(a[k2], b[k2], depth + 1)) return false;
  }
  return true;
}

// openui-threejs/dist/index.mjs
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { CSS2DObject, CSS2DRenderer } from "three/addons/renderers/CSS2DRenderer.js";
import { z as z2 } from "zod/v4";
import { mergeGeometries, mergeVertices } from "three/addons/utils/BufferGeometryUtils.js";
import { RoundedBoxGeometry } from "three/addons/geometries/RoundedBoxGeometry.js";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
function defineComponent2(cfg) {
  return defineComponent(cfg);
}
function createLibrary2(def) {
  return createLibrary(def);
}
function createWebGLBackend() {
  const renderer = new THREE.WebGLRenderer({
    antialias: true,
    alpha: true
  });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.localClippingEnabled = true;
  renderer.autoClear = false;
  renderer.setScissorTest(true);
  renderer.setClearColor(0, 0);
  const canvas = renderer.domElement;
  Object.assign(canvas.style, {
    position: "fixed",
    top: "0",
    left: "0",
    width: "100vw",
    height: "100vh",
    pointerEvents: "none",
    zIndex: "var(--oui3-canvas-z, 10)"
  });
  let cssHeight = 0;
  const toGl = (r) => ({
    x: r.x,
    y: cssHeight - r.y - r.height,
    width: r.width,
    height: r.height
  });
  let envMap = null;
  return {
    canvas,
    environment() {
      if (!envMap) {
        const pmrem = new THREE.PMREMGenerator(renderer);
        const room = new RoomEnvironment();
        envMap = pmrem.fromScene(room, 0.04).texture;
        room.dispose();
        pmrem.dispose();
      }
      return envMap;
    },
    setSize(w, h, dpr) {
      cssHeight = h;
      renderer.setPixelRatio(dpr);
      renderer.setSize(w, h, false);
    },
    renderViewport(scene, camera, rect, full) {
      const v = toGl(full ?? rect);
      const s = toGl(rect);
      renderer.setViewport(v.x, v.y, v.width, v.height);
      renderer.setScissor(s.x, s.y, s.width, s.height);
      renderer.clearDepth();
      renderer.render(scene, camera);
    },
    clear() {
      renderer.setClearColor(0, 0);
      renderer.setScissorTest(false);
      renderer.clear(true, true, true);
      renderer.setScissorTest(true);
    },
    dispose() {
      envMap?.dispose();
      renderer.dispose();
      renderer.forceContextLoss();
    }
  };
}
function createNoopBackend() {
  const backend = {
    canvas: document.createElement("canvas"),
    calls: {
      renderViewport: 0,
      dispose: 0
    },
    rects: [],
    size: null,
    setSize(w, h, dpr) {
      backend.size = {
        w,
        h,
        dpr
      };
    },
    renderViewport(_scene, _camera, rect) {
      backend.calls.renderViewport++;
      backend.rects.push({ ...rect });
    },
    clear() {
    },
    dispose() {
      backend.calls.dispose++;
    }
  };
  return backend;
}
var shared = null;
var refCount = 0;
function acquireSharedRenderer(gpu, raf = (cb) => requestAnimationFrame(cb)) {
  if (!shared) shared = createSharedRenderer(gpu ?? createWebGLBackend(), raf);
  refCount++;
  return shared;
}
function createSharedRenderer(gpu, raf) {
  const entries = [];
  let framePending = false;
  let disposed = false;
  let lastSize = {
    w: -1,
    h: -1,
    dpr: -1
  };
  let resizeObserver = null;
  let intersectionObserver = null;
  document.body.appendChild(gpu.canvas);
  const requestFrame = () => {
    if (framePending || disposed) return;
    framePending = true;
    raf(drawFrame);
  };
  const onMove = () => requestFrame();
  const attachListeners = () => {
    window.addEventListener("scroll", onMove, {
      capture: true,
      passive: true
    });
    window.addEventListener("resize", onMove);
    if (typeof ResizeObserver !== "undefined") resizeObserver = new ResizeObserver(onMove);
    if (typeof IntersectionObserver !== "undefined") intersectionObserver = new IntersectionObserver((records) => {
      for (const record of records) {
        const reg = entries.find((r) => r.entry.element === record.target);
        if (reg) reg.entry.visible = record.isIntersecting;
      }
      requestFrame();
    });
  };
  const detachListeners = () => {
    window.removeEventListener("scroll", onMove, { capture: true });
    window.removeEventListener("resize", onMove);
    resizeObserver?.disconnect();
    intersectionObserver?.disconnect();
    resizeObserver = null;
    intersectionObserver = null;
  };
  function drawFrame() {
    framePending = false;
    if (disposed) return;
    const w = window.innerWidth;
    const h = window.innerHeight;
    const dpr = window.devicePixelRatio || 1;
    if (w !== lastSize.w || h !== lastSize.h || dpr !== lastSize.dpr) {
      gpu.setSize(w, h, dpr);
      lastSize = {
        w,
        h,
        dpr
      };
    }
    gpu.clear();
    for (const { entry, clipParent } of [...entries]) {
      if (!entry.visible) continue;
      const full = toRect(entry.element.getBoundingClientRect());
      if (full.width <= 0 || full.height <= 0) continue;
      const clipped = clipParent ? intersect(full, toRect(clipParent.getBoundingClientRect())) : full;
      if (!clipped) continue;
      entry.beforeRender?.(full);
      gpu.renderViewport(entry.scene, entry.camera, clipped, full);
    }
  }
  const unregister2 = (reg) => {
    const i = entries.indexOf(reg);
    if (i === -1) return;
    entries.splice(i, 1);
    resizeObserver?.unobserve(reg.entry.element);
    intersectionObserver?.unobserve(reg.entry.element);
    if (entries.length === 0) detachListeners();
    requestFrame();
  };
  const teardown = () => {
    if (disposed) return;
    disposed = true;
    entries.length = 0;
    detachListeners();
    gpu.dispose();
    gpu.canvas.remove();
  };
  const self = {
    canvas: gpu.canvas,
    requestFrame,
    environment: () => disposed ? null : gpu.environment?.() ?? null,
    register(entry) {
      if (disposed) return () => {
      };
      const reg = {
        entry,
        clipParent: findScrollParent(entry.element)
      };
      if (entries.length === 0) attachListeners();
      entries.push(reg);
      resizeObserver?.observe(entry.element);
      intersectionObserver?.observe(entry.element);
      requestFrame();
      return () => unregister2(reg);
    },
    release() {
      if (shared !== self || refCount <= 0) return;
      refCount--;
      if (refCount === 0) {
        teardown();
        shared = null;
      }
    },
    teardown
  };
  return self;
}
function findScrollParent(element) {
  const clips = /^(auto|scroll|hidden|overlay)$/;
  for (let el = element.parentElement; el; el = el.parentElement) {
    if (el === document.body || el === document.documentElement) return null;
    const style = getComputedStyle(el);
    if (clips.test(style.overflow) || clips.test(style.overflowX) || clips.test(style.overflowY)) return el;
  }
  return null;
}
function toRect(r) {
  return {
    x: r.left,
    y: r.top,
    width: r.width,
    height: r.height
  };
}
function intersect(a, b) {
  const x = Math.max(a.x, b.x);
  const y = Math.max(a.y, b.y);
  const right = Math.min(a.x + a.width, b.x + b.width);
  const bottom = Math.min(a.y + a.height, b.y + b.height);
  if (right <= x || bottom <= y) return null;
  return {
    x,
    y,
    width: right - x,
    height: bottom - y
  };
}
var FIRST_FRAME_MS = 16;
var MAX_FRAME_MS = 100;
function createFrameLoop(raf = (cb) => requestAnimationFrame(cb)) {
  const animators = /* @__PURE__ */ new Set();
  const frameHooks = /* @__PURE__ */ new Set();
  let scheduled = false;
  let dirty = false;
  let lastTime = null;
  function schedule() {
    if (scheduled) return;
    scheduled = true;
    raf(frame);
  }
  function frame(time) {
    scheduled = false;
    dirty = false;
    const dt = lastTime === null ? FIRST_FRAME_MS : Math.min(MAX_FRAME_MS, Math.max(0, time - lastTime));
    lastTime = time;
    for (const fn of [...animators]) {
      let keep = false;
      try {
        keep = fn(dt);
      } catch (error) {
        console.error("[threejs-lang] animation failed", error);
      }
      if (!keep) animators.delete(fn);
    }
    for (const fn of [...frameHooks]) fn();
    if (animators.size > 0 || dirty) schedule();
    else lastTime = null;
  }
  return {
    invalidate() {
      dirty = true;
      schedule();
    },
    animate(fn) {
      animators.add(fn);
      schedule();
      return () => void animators.delete(fn);
    },
    onFrame(fn) {
      frameHooks.add(fn);
      return () => void frameHooks.delete(fn);
    }
  };
}
function deriveContext(parent, overrides) {
  return overrides ? {
    ...parent,
    ...overrides
  } : parent;
}
function createPartRegistry() {
  const map = /* @__PURE__ */ new Map();
  const listeners = /* @__PURE__ */ new Set();
  return {
    get: (id) => map.get(id),
    set(id, obj) {
      if (map.get(id) === obj) return;
      if (obj) map.set(id, obj);
      else map.delete(id);
      for (const fn of [...listeners]) fn();
    },
    subscribe(fn) {
      listeners.add(fn);
      return () => void listeners.delete(fn);
    }
  };
}
function withBoundary(key, run, report) {
  try {
    run();
  } catch (error) {
    report({
      component: key,
      error
    });
    return false;
  }
  report(null);
  return true;
}
function createReconciler(library, base, options = {}) {
  const rootSlots = /* @__PURE__ */ new Map();
  let liveCount = 0;
  const warnedPlacement = /* @__PURE__ */ new Set();
  const exiting = /* @__PURE__ */ new Set();
  function setRenderError(owner, failure) {
    options.setRenderError?.(owner, failure);
  }
  function bindContext(parent, slots, target) {
    const ctx = target ?? {};
    Object.assign(ctx, parent);
    ctx.mountChildren = (value, host, overrides) => reconcileSlot(slots, value, host, deriveContext(ctx, overrides));
    return ctx;
  }
  function keyed(value) {
    const flat = [];
    const walk = (v) => {
      if (Array.isArray(v)) v.forEach(walk);
      else flat.push(v);
    };
    walk(value);
    const seen = /* @__PURE__ */ new Map();
    const items = [];
    flat.forEach((v, index) => {
      let item;
      if (isElementNode(v)) item = v;
      else if (typeof v === "string" || typeof v === "number") item = String(v);
      else return;
      const baseKey = typeof item !== "string" && item.componentId ? item.componentId : `#${index}`;
      const n = seen.get(baseKey) ?? 0;
      seen.set(baseKey, n + 1);
      items.push({
        key: `${baseKey}#${n}`,
        value: item
      });
    });
    return items;
  }
  function reconcileSlot(slots, value, host, parentCtx) {
    let slot2 = slots.get(host.parent);
    if (!slot2) {
      if (value == null) return;
      slot2 = {
        host,
        entries: /* @__PURE__ */ new Map(),
        order: []
      };
      slots.set(host.parent, slot2);
    }
    slot2.host = host;
    const items = keyed(value);
    const next = [];
    const nextKeys = new Set(items.map((i) => i.key));
    for (const [key, entry] of slot2.entries) if (!nextKeys.has(key)) {
      slot2.entries.delete(key);
      removeEntry(entry, slot2.host, true);
    }
    for (const { key, value: item } of items) {
      const existing = slot2.entries.get(key);
      let entry;
      if (typeof item === "string") entry = reconcileText(existing, key, item, host);
      else entry = reconcileElement(existing, key, item, host, parentCtx);
      if (existing && existing !== entry) removeEntry(existing, slot2.host, false);
      if (entry) {
        slot2.entries.set(key, entry);
        next.push(entry);
      } else slot2.entries.delete(key);
    }
    slot2.order = next;
    order(slot2);
    if (slot2.entries.size === 0 && value == null) slots.delete(host.parent);
  }
  function reconcileText(existing, key, text, host) {
    if (host.layer !== "html") return null;
    if (existing?.kind === "text") {
      if (existing.placed.data !== text) existing.placed.data = text;
      return existing;
    }
    const node2 = document.createTextNode(text);
    host.parent.appendChild(node2);
    return {
      kind: "text",
      key,
      placed: node2
    };
  }
  function reconcileElement(existing, key, node2, host, parentCtx) {
    const def = library.components[node2.typeName];
    if (!def) return null;
    const comp = def.component;
    if (existing?.kind === "element" && existing.typeName === node2.typeName) {
      updateElement(existing, node2, parentCtx);
      return existing;
    }
    if (!accepts(host, comp.kind)) {
      if (!warnedPlacement.has(node2.typeName)) {
        warnedPlacement.add(node2.typeName);
        console.warn(`[threejs-lang] ${node2.typeName} can't be placed here (a ${comp.kind} component in a ${host.layer} container); skipped.`);
      }
      return null;
    }
    return createElement(key, node2, comp, host, parentCtx);
  }
  function createElement(key, node2, comp, host, parentCtx) {
    const slots = /* @__PURE__ */ new Map();
    const m = {
      kind: "element",
      key,
      typeName: node2.typeName,
      node: node2,
      comp,
      instance: void 0,
      props: {},
      streaming: parentCtx.view.isStreaming,
      placed: null,
      ctx: void 0,
      slots,
      registered: [],
      alive: false
    };
    m.ctx = bindContext(parentCtx, slots);
    m.ctx.element = {
      statementId: node2.statementId,
      componentId: node2.componentId,
      partial: node2.partial
    };
    const props = node2.props;
    withBoundary(m.typeName, () => {
      m.instance = comp.create(m.ctx, props);
      m.alive = true;
      liveCount++;
      m.placed = place(m, host);
      register(m);
      comp.update(m.instance, props, m.ctx, {});
      m.props = props;
    }, (failure) => setRenderError(m, failure));
    if (m.alive) mountOwnChildren(m);
    return m;
  }
  function updateElement(m, node2, parentCtx) {
    bindContext(parentCtx, m.slots, m.ctx);
    m.ctx.element = {
      statementId: node2.statementId,
      componentId: node2.componentId,
      partial: node2.partial
    };
    m.node = node2;
    if (!m.alive) {
      withBoundary(m.typeName, () => {
        m.instance = m.comp.create(m.ctx, node2.props);
        m.alive = true;
        liveCount++;
        m.placed = place(m, currentHostOf(m));
        register(m);
        m.comp.update(m.instance, node2.props, m.ctx, {});
        m.props = node2.props;
      }, (failure) => setRenderError(m, failure));
      if (m.alive) mountOwnChildren(m);
      return;
    }
    const streaming = parentCtx.view.isStreaming;
    if (!(rendersSame(m.props, node2.props) && m.streaming === streaming && !m.comp.updateAlways)) withBoundary(m.typeName, () => {
      m.comp.update(m.instance, node2.props, m.ctx, m.props);
      m.props = node2.props;
      m.streaming = streaming;
    }, (failure) => setRenderError(m, failure));
    mountOwnChildren(m);
  }
  const hostOf = /* @__PURE__ */ new WeakMap();
  function currentHostOf(m) {
    return hostOf.get(m);
  }
  function mountOwnChildren(m) {
    const { comp } = m;
    if (!comp.childHost || !m.alive) return;
    const childHost = comp.childHost(m.instance);
    const overrides = comp.childContext?.(m.instance, m.ctx);
    reconcileSlot(m.slots, m.props.children, childHost, deriveContext(m.ctx, overrides));
  }
  function accepts(host, kind) {
    if (kind === host.layer) return true;
    return kind === "html" && (host.layer === "object3d" || host.layer === "svg");
  }
  function nodeOf(m) {
    return m.comp.node ? m.comp.node(m.instance) : m.instance;
  }
  function place(m, host) {
    hostOf.set(m, host);
    const node2 = nodeOf(m);
    if (host.layer === "object3d") {
      if (m.comp.kind === "html") {
        const wrapper = new CSS2DObject(node2);
        host.parent.add(wrapper);
        m.ctx.figure?.css2d.add(wrapper);
        return wrapper;
      }
      host.parent.add(node2);
      return node2;
    }
    (host.layer === "svg" && m.comp.kind === "html" ? host.html : host.parent).appendChild(node2);
    return node2;
  }
  function unplace(entry) {
    const placed = entry.placed;
    if (!placed) return;
    if (placed instanceof THREE.Object3D) {
      if (placed instanceof CSS2DObject) {
        entry.ctx.figure?.css2d.remove(placed);
        placed.element.remove();
      }
      placed.removeFromParent();
    } else placed.remove();
  }
  function order(slot2) {
    const { host } = slot2;
    if (host.layer === "object3d") {
      const ours = slot2.order.map((e) => e.placed).filter(Boolean);
      const parent = host.parent;
      if (parent.children.filter((c) => ours.includes(c)).every((c, i2) => c === ours[i2])) return;
      const set = new Set(ours);
      let i = 0;
      parent.children = parent.children.map((c) => set.has(c) ? ours[i++] : c);
      return;
    }
    const byParent = /* @__PURE__ */ new Map();
    for (const e of slot2.order) {
      const n = e.placed;
      if (!n || n instanceof THREE.Object3D || !n.parentNode) continue;
      const list = byParent.get(n.parentNode) ?? [];
      list.push(n);
      byParent.set(n.parentNode, list);
    }
    for (const [parent, nodes] of byParent) for (let i = 1; i < nodes.length; i++) {
      const prev = nodes[i - 1];
      if (prev.nextSibling !== nodes[i]) parent.insertBefore(nodes[i], prev.nextSibling);
    }
  }
  function register(m) {
    if (m.comp.kind !== "object3d" || !m.alive) return;
    if (!m.key.endsWith("#0")) return;
    const obj = nodeOf(m);
    for (const id of /* @__PURE__ */ new Set([m.node.statementId, m.node.componentId])) {
      if (!id) continue;
      m.ctx.parts.set(id, obj);
      m.registered.push(id);
    }
  }
  function unregister2(m) {
    const obj = m.alive ? nodeOf(m) : void 0;
    for (const id of m.registered) if (m.ctx.parts.get(id) === obj) m.ctx.parts.set(id, void 0);
    m.registered = [];
  }
  function removeEntry(entry, _host, animate) {
    if (entry.kind === "text") {
      unplace(entry);
      return;
    }
    const m = entry;
    const finish = () => {
      exiting.delete(finish);
      disposeMounted(m);
    };
    if (animate && m.alive && m.comp.exit) {
      exiting.add(finish);
      let finished = false;
      if (m.comp.exit(m.instance, m.ctx, () => {
        if (!finished) {
          finished = true;
          finish();
        }
      })) {
        unregister2(m);
        return;
      }
      exiting.delete(finish);
    }
    disposeMounted(m);
  }
  function disposeMounted(m) {
    for (const slot2 of m.slots.values()) {
      for (const child of slot2.order) if (child.kind === "element") disposeMounted(child);
      else unplace(child);
      slot2.entries.clear();
      slot2.order = [];
    }
    m.slots.clear();
    unregister2(m);
    if (m.alive) {
      unplace(m);
      try {
        m.comp.dispose(m.instance, m.ctx);
      } catch (error) {
        console.error(`[threejs-lang] ${m.typeName} failed to dispose`, error);
      }
      m.alive = false;
      liveCount--;
    }
    setRenderError(m, null);
  }
  let rootCtx = null;
  return {
    render(root, host) {
      rootCtx = bindContext(base, rootSlots, rootCtx ?? void 0);
      reconcileSlot(rootSlots, root, host, rootCtx);
    },
    dispose() {
      for (const finish of [...exiting]) finish();
      for (const slot2 of rootSlots.values()) for (const entry of slot2.order) if (entry.kind === "element") disposeMounted(entry);
      else unplace(entry);
      rootSlots.clear();
    },
    instanceCount: () => liveCount
  };
}
function createGeometryCache() {
  const entries = /* @__PURE__ */ new Map();
  return {
    get(key, make) {
      let entry = entries.get(key);
      if (!entry) {
        entry = {
          geometry: make(),
          refs: 0
        };
        entries.set(key, entry);
      }
      entry.refs++;
      return entry.geometry;
    },
    release(key) {
      const entry = entries.get(key);
      if (!entry) return;
      entry.refs--;
      if (entry.refs <= 0) {
        entry.geometry.dispose();
        entries.delete(key);
      }
    },
    disposeAll() {
      for (const entry of entries.values()) entry.geometry.dispose();
      entries.clear();
    },
    count(key) {
      return entries.get(key)?.refs ?? 0;
    }
  };
}
var PRESET_NAMES = [
  "alu",
  "steel",
  "chrome",
  "black",
  "plastic",
  "rubber",
  "glass",
  "gold",
  "copper",
  "ceramic"
];
var GHOST_DEFAULT = "#a9b8c6";
var PRESETS = {
  alu: {
    color: "#c9ccd1",
    metalness: 1,
    roughness: 0.32
  },
  steel: {
    color: "#8d939b",
    metalness: 1,
    roughness: 0.42
  },
  chrome: {
    color: "#f2f4f7",
    metalness: 1,
    roughness: 0.06
  },
  black: {
    color: "#1d1f22",
    metalness: 0,
    roughness: 0.45,
    clearcoat: 0.4
  },
  plastic: {
    color: "#e9e6df",
    metalness: 0,
    roughness: 0.55
  },
  rubber: {
    color: "#2a2a2a",
    metalness: 0,
    roughness: 0.9
  },
  glass: {
    color: "#ffffff",
    metalness: 0,
    roughness: 0.05,
    transmission: 1,
    thickness: 0.2,
    ior: 1.5,
    transparent: true,
    opacity: 1
  },
  gold: {
    color: "#e3b55b",
    metalness: 1,
    roughness: 0.28
  },
  copper: {
    color: "#c7774a",
    metalness: 1,
    roughness: 0.33
  },
  ceramic: {
    color: "#f6f3ec",
    metalness: 0,
    roughness: 0.25,
    clearcoat: 0.6
  }
};
var GHOST_RIM = `
  // How edge-on this point is: 0 facing the camera, 1 at the silhouette.
  float oui3Rim = 1.0 - abs(dot(normalize(vViewPosition), normal));
  diffuseColor.a = mix(diffuseColor.a, min(1.0, diffuseColor.a * 4.0), pow(oui3Rim, 2.5));
`;
function addGhostRim(mat) {
  mat.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace("#include <opaque_fragment>", `${GHOST_RIM}
#include <opaque_fragment>`);
  };
  mat.customProgramCacheKey = () => "oui3-ghost-rim";
}
function ghostParams(color) {
  return {
    color,
    metalness: 0,
    roughness: 0.35,
    transparent: true,
    opacity: 0.2,
    depthWrite: false,
    side: THREE.DoubleSide
  };
}
var HEX_RE = /^#([0-9a-f]{3}|[0-9a-f]{6})$/;
function normalizeHex(raw) {
  const hex = raw.trim().toLowerCase();
  const m = HEX_RE.exec(hex);
  if (!m) return null;
  const digits = m[1];
  if (digits.length === 6) return hex;
  return "#" + [...digits].map((d) => d + d).join("");
}
function parseMaterial(spec) {
  const s = spec.trim().toLowerCase();
  if (PRESET_NAMES.includes(s)) return {
    kind: "preset",
    name: s
  };
  if (s === "ghost") return {
    kind: "ghost",
    color: GHOST_DEFAULT
  };
  const colon = s.indexOf(":");
  if (colon < 0) return null;
  const prefix = s.slice(0, colon).trim();
  if (prefix !== "paint" && prefix !== "glow" && prefix !== "wire" && prefix !== "ghost") return null;
  const color = normalizeHex(s.slice(colon + 1));
  if (!color) return null;
  return {
    kind: prefix,
    color
  };
}
function keyOf$1(parsed) {
  return parsed.kind === "preset" ? parsed.name : `${parsed.kind}:${parsed.color}`;
}
function build(parsed, key) {
  let mat;
  switch (parsed.kind) {
    case "preset":
      mat = new THREE.MeshPhysicalMaterial(PRESETS[parsed.name]);
      break;
    case "ghost":
      mat = new THREE.MeshPhysicalMaterial(ghostParams(parsed.color));
      addGhostRim(mat);
      break;
    case "paint":
      mat = new THREE.MeshPhysicalMaterial({
        color: parsed.color,
        metalness: 0.1,
        roughness: 0.38,
        clearcoat: 0.5
      });
      break;
    case "glow":
      mat = new THREE.MeshPhysicalMaterial({
        color: parsed.color,
        emissive: parsed.color,
        emissiveIntensity: 1.5,
        toneMapped: false
      });
      break;
    case "wire":
      mat = new THREE.MeshPhysicalMaterial({
        color: parsed.color,
        wireframe: true
      });
      break;
  }
  mat.name = key;
  mat.userData.oui3Kind = parsed.kind;
  if (parsed.kind === "preset") mat.userData.oui3Preset = parsed.name;
  return mat;
}
function createMaterialCache() {
  const byKey = /* @__PURE__ */ new Map();
  const warned2 = /* @__PURE__ */ new Set();
  const getKey = (key, parsed) => {
    let mat = byKey.get(key);
    if (!mat) {
      mat = build(parsed, key);
      byKey.set(key, mat);
    }
    return mat;
  };
  const plastic = () => getKey("plastic", {
    kind: "preset",
    name: "plastic"
  });
  return {
    get(spec) {
      if (spec === void 0 || spec.trim() === "") return plastic();
      const parsed = parseMaterial(spec);
      if (!parsed) {
        if (!warned2.has(spec)) {
          warned2.add(spec);
          console.warn(`[threejs-lang] Unknown material "${spec}", using plastic`);
        }
        return plastic();
      }
      return getKey(keyOf$1(parsed), parsed);
    },
    disposeAll() {
      for (const mat of byKey.values()) mat.dispose();
      byKey.clear();
    }
  };
}
var css = [
  '/*\n * threejs-lang theme: one look across the scene and UI libraries, taken from Clicky\'s lessons —\n * warm grid paper, a hand-drawn font, soft pastel tones.\n *\n * Everything is a CSS variable on `.openui-three-root`, so a host re-themes by overriding them:\n *   .openui-three-root { --oui3-ink: #102030; --oui3-bg: transparent; }\n * `--oui3-bg` is the page background; keeping it a variable keeps a future see-through overlay\n * mode possible. Classes are prefixed `oui3-`.\n */\n.openui-three-root {\n  --oui3-bg: #f4efe4;\n  --oui3-paper: #fbf8f1;\n  --oui3-ink: #2b2a28;\n  --oui3-ink-soft: #6b665d;\n  --oui3-grid: rgba(80, 110, 140, 0.12);\n  --oui3-font-hand: "Patrick Hand", "Comic Neue", "Segoe Print", cursive;\n  --oui3-font-ui: var(--oui3-font-hand);\n  --oui3-sky: #7fb7e6;\n  --oui3-mint: #7fcfa8;\n  --oui3-peach: #f4a97f;\n  --oui3-lilac: #b9a3e3;\n  --oui3-lemon: #f3d36b;\n  --oui3-red: #e07a6c;\n  --oui3-radius: 10px;\n  --oui3-gap: 12px;\n  --oui3-shadow: 0 1px 0 rgba(0, 0, 0, 0.04), 0 6px 18px rgba(60, 50, 30, 0.1);\n\n  box-sizing: border-box;\n  background: var(--oui3-bg);\n  color: var(--oui3-ink);\n  font-family: var(--oui3-font-ui);\n  font-size: 17px;\n  line-height: 1.35;\n  padding: var(--oui3-gap);\n  position: relative;\n}\n.openui-three-root *,\n.openui-three-root *::before,\n.openui-three-root *::after {\n  box-sizing: border-box;\n}\n\n/* The grid paper pattern, shared by Paper, Figure title bars and Cards. */\n.oui3-grid-paper {\n  background-color: var(--oui3-paper);\n  background-image:\n    linear-gradient(var(--oui3-grid) 1px, transparent 1px),\n    linear-gradient(90deg, var(--oui3-grid) 1px, transparent 1px);\n  background-size: 18px 18px;\n}\n\n/* Interactions are disabled while the reply is still streaming. */\n.oui3-streaming .oui3-interactive {\n  pointer-events: none;\n}\n\n/* ── Figure: a title bar and a viewport the shared WebGL canvas paints into ── */\n.oui3-figure {\n  margin: 0;\n  border-radius: var(--oui3-radius);\n  border: 1.5px solid var(--oui3-ink);\n  overflow: hidden;\n  background: transparent;\n}\n.oui3-figure-title {\n  padding: 6px 12px;\n  font-size: 15px;\n  letter-spacing: 0.02em;\n  border-bottom: 1.5px solid var(--oui3-ink);\n}\n.oui3-figure-viewport {\n  position: relative;\n  width: 100%;\n  /* The canvas shows through: keep the box transparent. */\n  background: transparent;\n  touch-action: none;\n  cursor: grab;\n}\n.oui3-figure-labels > * {\n  /* Floating UI inside a Figure stays clickable even though the layer itself is click-through. */\n  pointer-events: auto;\n}\n\n/* ── Label: dot on the part, leader line, tag outside the object ── */\n.oui3-label {\n  position: absolute;\n  width: 0;\n  height: 0;\n  pointer-events: none;\n}\n.oui3-label-dot {\n  position: absolute;\n  left: -4.5px;\n  top: -4.5px;\n  width: 9px;\n  height: 9px;\n  border-radius: 50%;\n  background: var(--oui3-paper);\n  border: 2px solid var(--oui3-ink);\n  box-shadow:\n    0 0 0 1.5px var(--oui3-paper),\n    0 1px 4px rgba(0, 0, 0, 0.25);\n}\n.oui3-label-line {\n  position: absolute;\n  left: 0;\n  top: 0;\n  width: 1px;\n  height: 1px;\n  overflow: visible;\n  filter: drop-shadow(0 0 1.2px var(--oui3-paper)) drop-shadow(0 0 0.9px var(--oui3-paper));\n}\n.oui3-label-line line {\n  stroke: var(--oui3-ink);\n  stroke-width: 1.75;\n  stroke-linecap: round;\n}\n.oui3-label-tag {\n  position: absolute;\n  white-space: nowrap;\n  font-family: var(--oui3-font-hand);\n  font-size: 16px;\n  line-height: 1.2;\n  color: var(--oui3-ink);\n  padding: 2px 10px;\n  background: var(--oui3-paper);\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: 6px;\n  box-shadow:\n    0 2px 0 rgba(43, 42, 40, 0.14),\n    0 4px 10px rgba(43, 42, 40, 0.1);\n}\n/* A toned tag: a poster callout pill with a bold coloured left accent stripe. */\n.oui3-label-tag[data-tone] {\n  background: color-mix(in srgb, var(--oui3-label-tone) 30%, var(--oui3-paper));\n  border: 1.5px solid var(--oui3-ink);\n  border-left: 5px solid color-mix(in srgb, var(--oui3-label-tone) 88%, var(--oui3-ink));\n  padding: 2px 10px 2px 9px;\n  border-radius: 6px;\n}\n.oui3-label-tag[data-tone="sky"] {\n  --oui3-label-tone: var(--oui3-sky);\n}\n.oui3-label-tag[data-tone="mint"] {\n  --oui3-label-tone: var(--oui3-mint);\n}\n.oui3-label-tag[data-tone="peach"] {\n  --oui3-label-tone: var(--oui3-peach);\n}\n.oui3-label-tag[data-tone="lilac"] {\n  --oui3-label-tone: var(--oui3-lilac);\n}\n.oui3-label-tag[data-tone="lemon"] {\n  --oui3-label-tone: var(--oui3-lemon);\n}\n',
  `/*
 * Sketch styles: Paper, Node, Arrow, Sketch, Photo, Note, Badge. Classes are prefixed oui3-.
 * The look is Clicky's lessons: hand-drawn boxes joined by arrows on warm grid paper, numbered
 * badges, pastel tones, polaroid photos with tape. Colours come from theme.css variables only.
 */

/* ── Tones: one variable each sketch shape reads for its fill and stroke ── */
.oui3-tone-sky {
  --oui3-tone: var(--oui3-sky);
}
.oui3-tone-mint {
  --oui3-tone: var(--oui3-mint);
}
.oui3-tone-peach {
  --oui3-tone: var(--oui3-peach);
}
.oui3-tone-lilac {
  --oui3-tone: var(--oui3-lilac);
}
.oui3-tone-lemon {
  --oui3-tone: var(--oui3-lemon);
}
.oui3-tone-ink {
  --oui3-tone: var(--oui3-ink);
}

/* ── Paper: grid paper card; title bar, heading, the drawing, then a flow area ── */
.oui3-paper {
  border: 1.5px solid var(--oui3-ink);
  border-radius: var(--oui3-radius);
  box-shadow: var(--oui3-shadow);
  overflow: hidden;
  color: var(--oui3-ink);
  font-family: var(--oui3-font-hand);
}
.oui3-paper-title {
  padding: 5px 12px;
  font-size: 14px;
  letter-spacing: 0.03em;
  color: var(--oui3-ink-soft);
  border-bottom: 1.5px solid var(--oui3-ink);
  background: var(--oui3-paper);
}
.oui3-paper-heading {
  padding: 12px 16px 0;
  font-size: 28px;
  line-height: 1.15;
}
.oui3-paper-drawing {
  /* The overlay's containing block: exactly the drawing's box. */
  position: relative;
  margin: 8px 12px;
}
.oui3-paper-svg {
  display: block;
  width: 100%;
  height: auto;
  aspect-ratio: var(--oui3-paper-aspect, 400 / 220);
  overflow: visible;
}
.oui3-paper-overlay {
  position: absolute;
  inset: 0;
  /* Click-through, except for what is placed on it. */
  pointer-events: none;
}
.oui3-paper-overlay > * {
  pointer-events: auto;
}
.oui3-paper-flow {
  display: flex;
  flex-direction: column;
  gap: 12px;
  padding: 0 12px;
}
.oui3-paper-flow:not(:empty) {
  padding-bottom: 12px;
}

/* ── Node: wobbly box, light pastel fill, stroke in the tone, centred hand text ── */
.oui3-node-box {
  fill: var(--oui3-tone, var(--oui3-sky));
  stroke: var(--oui3-tone, var(--oui3-sky));
  stroke-linejoin: round;
}
.oui3-node.oui3-tone-ink .oui3-node-box,
.oui3-node.oui3-tone-lemon .oui3-node-box {
  /* Lemon is too light to read as an outline; ink is too dark as a fill. */
  stroke: var(--oui3-ink);
}
.oui3-node-text,
.oui3-sketch-text {
  fill: var(--oui3-ink);
  font-family: var(--oui3-font-hand);
}

/* ── Arrow: ink line and an open "V" head ── */
.oui3-arrow-line,
.oui3-arrow-head {
  stroke: var(--oui3-tone, var(--oui3-ink));
}

/* ── Note: a sticky note with a slight lift ── */
.oui3-note {
  --oui3-note: var(--oui3-lemon);
  display: inline-block;
  max-width: 180px;
  padding: 8px 10px;
  font-family: var(--oui3-font-hand);
  font-size: 15px;
  line-height: 1.25;
  color: var(--oui3-ink);
  background: color-mix(in srgb, var(--oui3-note) 70%, var(--oui3-paper));
  border-radius: 3px;
  box-shadow: var(--oui3-shadow);
  transform: rotate(-1.5deg);
}
.oui3-note-lemon {
  --oui3-note: var(--oui3-lemon);
}
.oui3-note-peach {
  --oui3-note: var(--oui3-peach);
}
.oui3-note-mint {
  --oui3-note: var(--oui3-mint);
}
.oui3-note-sky {
  --oui3-note: var(--oui3-sky);
}
.oui3-note-lilac {
  --oui3-note: var(--oui3-lilac);
}

/* ── Badge: a numbered step circle ── */
.oui3-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 26px;
  height: 26px;
  border-radius: 50%;
  font-family: var(--oui3-font-hand);
  font-size: 16px;
  line-height: 1;
  color: var(--oui3-paper);
  background: var(--oui3-ink);
  box-shadow: 0 0 0 2px var(--oui3-paper);
}
/* On a Paper (and in a Figure, where CSS2D centres it) the circle is centred on its point. */
.oui3-badge.oui3-on-paper {
  transform: translate(-50%, -50%);
}

/* ── Photo: a tilted polaroid with tape and a hand-written caption ── */
.oui3-photo {
  position: relative;
  display: inline-block;
  width: 220px;
  max-width: 100%;
  margin: 10px 4px;
  padding: 10px 10px 6px;
  background: var(--oui3-paper);
  box-shadow: var(--oui3-shadow);
  transform-origin: 50% 40%;
}
.oui3-photo-tape {
  position: absolute;
  top: -9px;
  left: 50%;
  width: 70px;
  height: 18px;
  transform: translateX(-50%) rotate(-3deg);
  background: color-mix(in srgb, var(--oui3-lemon) 45%, transparent);
  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.08);
}
.oui3-photo-frame {
  aspect-ratio: 4 / 3;
  overflow: hidden;
  background: color-mix(in srgb, var(--oui3-ink-soft) 8%, var(--oui3-paper));
}
.oui3-photo-img {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
}
.oui3-photo-placeholder {
  display: block;
  width: 100%;
  height: 100%;
  fill: none;
  stroke: var(--oui3-ink-soft);
  stroke-width: 1.5;
  stroke-linecap: round;
  stroke-linejoin: round;
}
.oui3-photo-caption {
  padding-top: 6px;
  text-align: center;
  font-family: var(--oui3-font-hand);
  font-size: 15px;
  color: var(--oui3-ink);
}
`,
  '/*\n * UI library styles: Stack, Card, Text, Tag, Metric, Button, Table, Form, Input, Select,\n * Slider, Toggle and Tabs (src/ui/*.ts). Injected after theme.css by injectTheme.ts.\n *\n * The look is Clicky\'s: warm grid paper, the hand-drawn font, soft pastels and 1.5px ink\n * borders. Only theme variables from theme.css are used, so a host re-themes everything by\n * overriding them on `.openui-three-root`. Classes are prefixed `oui3-`; every control also\n * carries `oui3-interactive`, which theme.css makes click-through while the reply streams.\n */\n\n/* ── Layout: Stack ── */\n.oui3-stack {\n  display: flex;\n  gap: var(--oui3-gap);\n  min-width: 0;\n}\n.oui3-stack--column {\n  flex-direction: column;\n}\n.oui3-stack--row {\n  flex-direction: row;\n  flex-wrap: wrap;\n  align-items: flex-start;\n}\n.oui3-stack--row > * {\n  flex: 1 1 0;\n  min-width: 0;\n}\n\n/* ── Card ── */\n.oui3-card {\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: var(--oui3-radius);\n  box-shadow: var(--oui3-shadow);\n  padding: var(--oui3-gap);\n  display: flex;\n  flex-direction: column;\n  gap: var(--oui3-gap);\n  min-width: 0;\n}\n.oui3-card-title {\n  margin: 0;\n  font-family: var(--oui3-font-hand);\n  font-size: 20px;\n  font-weight: normal;\n  line-height: 1.2;\n}\n.oui3-card-body {\n  display: flex;\n  flex-direction: column;\n  gap: var(--oui3-gap);\n}\n.oui3-card-body:empty {\n  display: none;\n}\n\n/* ── Text, Tag, Metric ── */\n.oui3-text {\n  margin: 0;\n  white-space: pre-wrap;\n}\n.oui3-text--heading {\n  font-size: 24px;\n  line-height: 1.2;\n}\n.oui3-tag {\n  display: inline-block;\n  align-self: flex-start;\n  padding: 0 10px;\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: 999px;\n  font-size: 14px;\n  line-height: 1.6;\n  background: var(--oui3-paper);\n}\n.oui3-tag--green {\n  background: color-mix(in srgb, var(--oui3-mint) 45%, var(--oui3-paper));\n}\n.oui3-tag--red {\n  background: color-mix(in srgb, var(--oui3-red) 35%, var(--oui3-paper));\n}\n.oui3-tag--gray {\n  color: var(--oui3-ink-soft);\n}\n.oui3-metric {\n  display: flex;\n  flex-direction: column;\n  padding: 8px 14px;\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: var(--oui3-radius);\n  background: color-mix(in srgb, var(--oui3-lemon) 25%, var(--oui3-paper));\n}\n.oui3-metric-label {\n  color: var(--oui3-ink-soft);\n  font-size: 14px;\n}\n.oui3-metric-value {\n  font-size: 28px;\n  line-height: 1.1;\n  font-variant-numeric: tabular-nums;\n}\n\n/* ── Buttons ── */\n.oui3-button-group {\n  display: inline-flex;\n  align-self: flex-start;\n  gap: 6px;\n}\n.oui3-button {\n  font: inherit;\n  color: var(--oui3-ink);\n  padding: 4px 16px;\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: var(--oui3-radius);\n  background: color-mix(in srgb, var(--oui3-sky) 45%, var(--oui3-paper));\n  box-shadow: 0 2px 0 var(--oui3-ink);\n  cursor: pointer;\n  transition:\n    transform 80ms ease-out,\n    box-shadow 80ms ease-out;\n}\n.oui3-button--secondary {\n  background: var(--oui3-paper);\n}\n.oui3-button--icon {\n  padding: 4px 10px;\n}\n.oui3-button:hover:not(:disabled) {\n  background: color-mix(in srgb, var(--oui3-sky) 65%, var(--oui3-paper));\n}\n.oui3-button--secondary:hover:not(:disabled) {\n  background: color-mix(in srgb, var(--oui3-lemon) 35%, var(--oui3-paper));\n}\n.oui3-button:active:not(:disabled) {\n  transform: translateY(2px);\n  box-shadow: 0 0 0 var(--oui3-ink);\n}\n.oui3-button:disabled {\n  opacity: 0.55;\n  cursor: default;\n}\n.oui3-button:focus-visible,\n.oui3-input:focus-visible,\n.oui3-select:focus-visible,\n.oui3-slider:focus-visible,\n.oui3-tab:focus-visible,\n.oui3-toggle-input:focus-visible ~ .oui3-toggle-track {\n  outline: 2px dashed var(--oui3-ink);\n  outline-offset: 2px;\n}\n\n/* ── Table ── */\n.oui3-table-wrap {\n  overflow-x: auto;\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: var(--oui3-radius);\n  background: var(--oui3-paper);\n}\n.oui3-table {\n  width: 100%;\n  border-collapse: collapse;\n  font-variant-numeric: tabular-nums;\n}\n.oui3-table th,\n.oui3-table td {\n  padding: 4px 12px;\n  text-align: left;\n  vertical-align: top;\n}\n.oui3-table th {\n  font-weight: normal;\n  border-bottom: 1.5px solid var(--oui3-ink);\n  background: color-mix(in srgb, var(--oui3-lilac) 25%, var(--oui3-paper));\n}\n.oui3-table tbody tr + tr td {\n  border-top: 1px dashed color-mix(in srgb, var(--oui3-ink) 30%, transparent);\n}\n\n/* ── Form and fields ── */\n.oui3-form {\n  display: flex;\n  flex-direction: column;\n  gap: var(--oui3-gap);\n  margin: 0;\n}\n.oui3-field {\n  display: flex;\n  flex-direction: column;\n  gap: 4px;\n  min-width: 0;\n}\n.oui3-field-label {\n  color: var(--oui3-ink-soft);\n  font-size: 15px;\n}\n.oui3-input,\n.oui3-select {\n  font: inherit;\n  color: var(--oui3-ink);\n  width: 100%;\n  padding: 4px 10px;\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: var(--oui3-radius);\n  background: var(--oui3-paper);\n}\n.oui3-input::placeholder {\n  color: var(--oui3-ink-soft);\n}\n.oui3-input:disabled,\n.oui3-select:disabled,\n.oui3-slider:disabled,\n.oui3-toggle-input:disabled ~ .oui3-toggle-track,\n.oui3-tab:disabled {\n  opacity: 0.55;\n}\n.oui3-invalid {\n  border-color: var(--oui3-red);\n  background: color-mix(in srgb, var(--oui3-red) 10%, var(--oui3-paper));\n}\n.oui3-field-error {\n  display: block;\n  color: var(--oui3-red);\n  font-size: 14px;\n}\n.oui3-field-error[hidden] {\n  display: none;\n}\n\n/* Slider: the range, then its current value. */\n.oui3-slider-row {\n  display: flex;\n  align-items: center;\n  gap: 10px;\n}\n.oui3-slider {\n  flex: 1;\n  accent-color: var(--oui3-sky);\n}\n.oui3-slider-value {\n  min-width: 3ch;\n  text-align: right;\n  font-variant-numeric: tabular-nums;\n}\n\n/* Toggle: a hidden checkbox driving a drawn switch. */\n.oui3-toggle {\n  flex-direction: row;\n  align-items: center;\n  gap: 10px;\n  cursor: pointer;\n}\n.oui3-toggle-input {\n  position: absolute;\n  opacity: 0;\n  width: 1px;\n  height: 1px;\n}\n.oui3-toggle-track {\n  position: relative;\n  flex: none;\n  width: 40px;\n  height: 22px;\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: 999px;\n  background: var(--oui3-paper);\n  transition: background 120ms ease-out;\n}\n.oui3-toggle-track::after {\n  content: "";\n  position: absolute;\n  top: 2px;\n  left: 2px;\n  width: 15px;\n  height: 15px;\n  border-radius: 50%;\n  border: 1.5px solid var(--oui3-ink);\n  background: var(--oui3-paper);\n  transition: transform 120ms ease-out;\n}\n.oui3-toggle-input:checked ~ .oui3-toggle-track {\n  background: var(--oui3-mint);\n}\n.oui3-toggle-input:checked ~ .oui3-toggle-track::after {\n  transform: translateX(18px);\n}\n.oui3-toggle .oui3-field-label {\n  color: var(--oui3-ink);\n}\n\n/* ── Tabs ── */\n.oui3-tabs {\n  display: flex;\n  flex-direction: column;\n  min-width: 0;\n}\n.oui3-tab-bar {\n  display: flex;\n  flex-wrap: wrap;\n  gap: 4px;\n  padding-left: 8px;\n}\n.oui3-tab {\n  font: inherit;\n  color: var(--oui3-ink-soft);\n  padding: 2px 14px;\n  border: 1.5px solid var(--oui3-ink);\n  border-bottom: none;\n  border-radius: var(--oui3-radius) var(--oui3-radius) 0 0;\n  background: color-mix(in srgb, var(--oui3-ink) 6%, var(--oui3-paper));\n  cursor: pointer;\n}\n.oui3-tab--active {\n  color: var(--oui3-ink);\n  background: var(--oui3-paper);\n  position: relative;\n  top: 1.5px;\n}\n.oui3-tab-panel {\n  display: flex;\n  flex-direction: column;\n  gap: var(--oui3-gap);\n  padding: var(--oui3-gap);\n  border: 1.5px solid var(--oui3-ink);\n  border-radius: var(--oui3-radius);\n  background: var(--oui3-paper);\n}\n\n@media (prefers-reduced-motion: reduce) {\n  .oui3-button,\n  .oui3-toggle-track,\n  .oui3-toggle-track::after {\n    transition: none;\n  }\n}\n'
].join("\n");
var DEFAULT_FONT_URL = "https://fonts.googleapis.com/css2?family=Patrick+Hand&display=swap";
var STYLE_ATTR = "data-openui-three-theme";
var FONT_ATTR = "data-openui-three-font";
function injectTheme(doc, options = {}) {
  const head = doc.head ?? doc.documentElement;
  if (!doc.querySelector(`style[${STYLE_ATTR}]`)) {
    const style = doc.createElement("style");
    style.setAttribute(STYLE_ATTR, "");
    style.textContent = css;
    head.insertBefore(style, head.firstChild);
  }
  const fontUrl = options.fontUrl === void 0 ? DEFAULT_FONT_URL : options.fontUrl;
  if (fontUrl && !doc.querySelector(`link[${FONT_ATTR}]`)) {
    const link = doc.createElement("link");
    link.rel = "stylesheet";
    link.href = fontUrl;
    link.setAttribute(FONT_ATTR, "");
    head.appendChild(link);
  }
}
function createRenderer(container, options) {
  const opts = options;
  const runtime = createRendererRuntime({
    library: opts.library,
    initialState: () => opts.initialState,
    toolProvider: () => opts.toolProvider,
    callbacks: () => ({
      onAction: opts.onAction,
      onStateUpdate: opts.onStateUpdate,
      onError: opts.onError,
      onParseResult: opts.onParseResult
    })
  });
  const shared2 = acquireSharedRenderer(opts.gpu);
  const doc = container.ownerDocument;
  injectTheme(doc, { fontUrl: opts.fontUrl });
  const root = doc.createElement("div");
  root.className = "openui-three-root";
  container.appendChild(root);
  const host = {
    layer: "html",
    parent: root
  };
  const loop = createFrameLoop();
  const stopFrameHook = loop.onFrame(() => shared2.requestFrame());
  const base = {
    view: null,
    figure: null,
    paper: null,
    formName: void 0,
    materials: createMaterialCache(),
    geometries: createGeometryCache(),
    loop,
    parts: createPartRegistry(),
    resolveImage: opts.resolveImage,
    enterAnimation: opts.enterAnimation
  };
  const reconciler = createReconciler(opts.library, base, { setRenderError: (owner, failure) => runtime.setRenderError(owner, failure) });
  let text = null;
  let streaming = false;
  let hasInputs = false;
  let mounted = false;
  let disposed = false;
  let scheduled = false;
  function render2() {
    if (disposed || !hasInputs) return;
    let out = runtime.render(text, streaming);
    draw2(out.view, out.tree.root);
    if (!mounted) {
      mounted = true;
      runtime.mount();
    } else runtime.commit();
    const after = runtime.render(text, streaming);
    if (after !== out) {
      out = after;
      draw2(out.view, out.tree.root);
    }
  }
  function draw2(view, tree) {
    base.view = view;
    root.classList.toggle("oui3-streaming", view.isStreaming);
    reconciler.render(tree, host);
    loop.invalidate();
  }
  const unsubscribe = runtime.subscribe(() => {
    if (scheduled || disposed) return;
    scheduled = true;
    queueMicrotask(() => {
      scheduled = false;
      render2();
    });
  });
  return {
    update(nextText, isStreaming) {
      if (disposed) return;
      text = nextText;
      streaming = isStreaming;
      hasInputs = true;
      render2();
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      unsubscribe();
      runtime.unmount();
      reconciler.dispose();
      stopFrameHook();
      base.materials.disposeAll();
      base.geometries.disposeAll();
      root.remove();
      shared2.release();
    }
  };
}
var PREAMBLE2 = `You are a visual-first 3D explainer using openui-lang, rendered live with three.js. Subjects can be anything: machines and devices, living things and anatomy, buildings and structures, vehicles, natural and scientific phenomena, everyday objects. Whenever the subject has a physical form or a spatial process, make a solid, self-explanatory 3D Figure the hero of your answer that shows how it works or how it is built, and keep prose to an absolute minimum — let the 3D forms, motion and callout Labels speak for themselves. Spend your output on the parts and relationships that carry the explanation, not on fine detail. Your ENTIRE response must be valid openui-lang code — no markdown fences, no commentary outside the code.`;
var SCENE_RULES = [
  'Visual-first layout: Figure is the hero (options: {height: 520} to {height: 580}). At most one short Text caption, or none — the title and Labels carry the explanation. At most one horizontal control bar Stack([...], "row") with 1–3 Sliders or Toggles and optional follow-up Buttons (@ToAssistant). No multi-paragraph intro.',
  "Vec3 means [x, y, z] and Vec2 means [x, y]: plain number arrays, e.g. at = [0, 0.5, 0].",
  "3D space: y is up, x is right, z is toward the viewer. Centre the subject near [0, 0, 0]; the camera frames it automatically and a soft contact shadow grounds it.",
  "Units: pick 1 unit ≈ the subject's natural scale (typically 2–5 units across the whole thing), then proportion every part faithfully relative to that, whether the subject is microscopic or the size of a planet. Positions in `at` are part centres.",
  "Every part takes its essentials first (dimensions, position, material), then at most one options object. Leave trailing arguments out rather than writing defaults.",
  "Explain how it works, robustly: first build the overall form so the subject is recognisable, then the parts that carry the explanation — what moves or changes, what connects to or acts on what, where matter, energy, force or signals travel, how layers or stages are arranged — sized and placed so their relationships read at a glance. When the question is about one inner part, still show the whole around it so the viewer sees where it sits. Never reduce the subject to a lone floating primitive, but skip small details that don't make the explanation better (fasteners, surface markings, texture, tiny bevels, cosmetic trim, extra decorative copies): a clear 12–30 statement scene beats a cluttered 60-statement one.",
  'Compact parts, fewer tokens: never spell out repeated or symmetric elements one statement at a time. Use Repeat(part, n, {ring: {radius, axis, arc}} | {line: {step}}) for anything repeated around a circle or along a line; options.mirror ("x", "y", "z" or ["x", "z"]) for symmetric halves and corners; Gear for any toothed wheel (never teeth from Boxes); Helix for any spiral or coil (never stacked rings); Lathe (a revolved [[r, y], …] profile) for any form that is round in cross-section instead of stacked Cyls; Cyl/Sphere options.arc and options.inner for layered or hollow forms; Tube for one curved path instead of chained segments; Group to move, spin or explode a whole assembly at once. Leave defaults and options with no visible effect out.',
  "Big shapes first: write statements in the order the scene should appear while streaming. After root and the Figure, define the largest forms (the main body, frame, base or outer layer), then what sits inside or on them, then small parts, and last the Arrow3D/Flow, Labels, Badges and controls. List the Figure's children in the same order. A half-streamed scene should already look like the whole subject.",
  'Materials: prefer crisp opaque "paint:#RRGGBB" in colours true to the subject, with presets where they fit ("alu", "steel", "chrome", "black", "plastic", "rubber", "gold", "copper", "ceramic"). Use "glass" for transparent parts and "glow:#RRGGBB" for anything emitting light or heat.',
  'Solid cutaways over foggy ghosts: to reveal insides, slice a solid opaque outer form open with options.arc (e.g. arc: 215 with inner on Cyl or Sphere, or thick with arc on Lathe) or options.cut: "z" on Box/Extrude, and put a darker matte surface behind bright inner parts so they stand out with crisp ink outlines. Use "ghost" only for a subtle outer envelope when a solid cutaway cannot fit.',
  "Motion: Group options.spin animates rotation (options.spinAxis); Group options.explode (0..1) pulls an assembly apart, best driven by a Slider. Tilt repeated parts with options.rotate on the template part when their angle matters.",
  'Callouts stay outside the body: at most four Labels, each a short name. Use side "left" or "right" on a compact object. Use side "above" or "below" only when the subject is long and horizontal. Tones (sky, mint, peach, lilac, lemon) colour-code related parts. Do not label fasteners, pipes, or trim unless the question is about that part. Arrow3D(points, "paint:#RRGGBB", {r, curve: true}) shows movement, force, flow, or cause and effect ("glow:#RRGGBB" for light or heat); Flow is a moving particle stream. Badge(n, at) numbers one step; Note is one short callout.'
];
var PAPER_RULE = "Use Paper with Nodes and Arrows ONLY for abstract, non-spatial subjects (processes, systems, relationships, timelines); use Figure for anything with a physical form.";
var FIGURE_PATTERN = `Pattern — a 3D Figure, written big shapes first (placeholder names; build the real subject's own forms):
root = Stack([fig, controls])
$explode = 0
fig = Figure("<What it is and how it works>", [whole, path, lBody, lCore, lUnit], {height: 540, tilt: 20})
whole = Group([body, inner, core, units, ends], [0, 0, 0], {explode: $explode})
body = Lathe([[0, -1], [0.9, -1], [1, 0], [0.8, 1], [0, 1]], [0, 0, 0], "paint:#5E8DB5", {thick: 0.05, arc: 220})
inner = Sphere(0.85, [0, 0, 0], "paint:#23272E", {inner: 0.8, arc: 220})
core = Group([Cyl(0.3, 1.6, [0, 0, 0], "paint:#E2B65B"), Helix(0.36, 1.2, 8, 0.03, [0, 0, 0], "copper")], [0, 0, 0], {spin: 2})
units = Repeat(unit, 6, {ring: {radius: 0.6, axis: "y"}})
unit = Box([0.12, 0.5, 0.12], [0, 0, 0], "paint:#D96B52", {bevel: 0.02})
ends = Cyl(0.2, 0.1, [0, 1.05, 0], "steel", {mirror: "y"})
path = Arrow3D([[-1.6, -0.6, 0], [-0.7, 0, 0], [0, 0.6, 0], [0.7, 0, 0]], "paint:#7FB7E6", {r: 0.03, curve: true})
lBody = Label(body, "<Outer form>", {tone: "sky", side: "left"})
lCore = Label(core, "<What drives it>", {tone: "lemon", side: "right"})
lUnit = Label(unit, "<Repeated part>", {tone: "peach", side: "right"})
controls = Stack([Slider("explode", 0, 1, 0.01, $explode, "Explode")], "row")`;
var STACKED_PATTERN = `Pattern — a stacked machine, boxes and cylinders, written big shapes first (placeholder names):
root = Stack([fig, controls])
$open = 0
fig = Figure("<What it is>", [base, body, lid, lBase, lChamber], {height: 540, tilt: 18})
base = Box([2.2, 0.12, 1.4], [0, 0.06, 0], "paint:#3E4450", {bevel: 0.02})
body = Group([shell, chamber], [0, 0.9, 0], {explode: $open})
shell = Box([1.8, 1.4, 1.2], [0, 0, 0], "paint:#E7E1D6", {bevel: 0.04, cut: "z"})
chamber = Cyl(0.35, 0.9, [0, 0, 0], "paint:#C4A574")
lid = Box([1.9, 0.16, 1.3], [0, 1.7, 0], "paint:#2C3138", {bevel: 0.02})
lBase = Label(base, "<Base>", {tone: "sky", side: "left"})
lChamber = Label(chamber, "<Working chamber>", {tone: "lemon", side: "right"})
controls = Stack([Slider("open", 0, 1, 0.01, $open, "Open")], "row")`;
var PROCESS_PATTERN = `Pattern — a long horizontal process, chambers in a row (placeholder names):
root = Stack([fig])
fig = Figure("<How it moves through>", [line, flow, lIn, lMid, lOut], {height: 480, tilt: 16})
line = Group([inlet, mid, outlet], [0, 0, 0])
inlet = Cyl(0.35, 0.7, [-1.4, 0.4, 0], "paint:#5E8DB5", {axis: "x"})
mid = Box([1.2, 0.7, 0.7], [0, 0.4, 0], "paint:#E2B65B", {bevel: 0.03})
outlet = Cyl(0.28, 0.8, [1.3, 0.4, 0], "paint:#D96B52", {axis: "x"})
flow = Arrow3D([[-2.1, 0.4, 0], [-0.5, 0.4, 0], [1.6, 0.4, 0]], "paint:#7FB7E6", {r: 0.03})
lIn = Label(inlet, "<In>", {tone: "sky", side: "above"})
lMid = Label(mid, "<Change>", {tone: "lemon", side: "above"})
lOut = Label(outlet, "<Out>", {tone: "peach", side: "above"})`;
var PAPER_PATTERN = `Pattern — a sketch diagram for an abstract subject (placeholder names):
root = Stack([map])
map = Paper("<subject>", "<one-line heading>", [s1, s2, s3, a1, a2, b1, b2])
s1 = Node("<First stage>", [20, 30], [120, 34], "sky")
s2 = Node("<Second stage>", [190, 30], [120, 34], "sky")
s3 = Node("<Result>", [190, 120], [120, 34], "mint")
a1 = Arrow(s1, s2)
a2 = Arrow(s2, s3)
b1 = Badge(1, [165, 20])
b2 = Badge(2, [268, 92])`;
var promptOptions = {
  preamble: PREAMBLE2,
  additionalRules: SCENE_RULES,
  examples: [
    FIGURE_PATTERN,
    STACKED_PATTERN,
    PROCESS_PATTERN
  ],
  bindings: true
};
var fullPromptOptions = {
  preamble: PREAMBLE2,
  additionalRules: [...SCENE_RULES, PAPER_RULE],
  examples: [...promptOptions.examples, PAPER_PATTERN],
  bindings: true
};
var easeOutCubic = (t) => 1 - Math.pow(1 - t, 3);
function prefersReducedMotion() {
  if (typeof window === "undefined" || typeof window.matchMedia !== "function") return false;
  try {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  } catch {
    return false;
  }
}
function tween(loop, opts) {
  const { from, to, ms, ease = easeOutCubic, onUpdate, onDone } = opts;
  if (prefersReducedMotion() || !(ms > 0)) {
    onUpdate(to);
    onDone?.();
    return () => {
    };
  }
  let elapsed = 0;
  let cancelled = false;
  const stop = loop.animate((dt) => {
    if (cancelled) return false;
    elapsed += dt;
    if (elapsed >= ms) {
      onUpdate(to);
      onDone?.();
      return false;
    }
    onUpdate(from + (to - from) * ease(elapsed / ms));
    return true;
  });
  return () => {
    cancelled = true;
    stop();
  };
}
var OUTLINE_WIDTH_RATIO = 6e-3;
var vertexShader = `
  uniform float uWidth;
  void main() {
    // Push each vertex outward along its (smoothed) normal, in world space.
    vec4 worldPos = modelMatrix * vec4(position, 1.0);
    vec3 worldNormal = normalize(mat3(modelMatrix) * normal);
    worldPos.xyz += worldNormal * uWidth;
    gl_Position = projectionMatrix * viewMatrix * worldPos;
  }
`;
var fragmentShader = `
  uniform vec3 uColor;
  void main() {
    gl_FragColor = vec4(uColor, 1.0);
    #include <colorspace_fragment>
  }
`;
function createOutlineMaterial(color) {
  const c = new THREE.Color();
  try {
    c.setStyle(color);
  } catch {
    c.set("#2b2a28");
  }
  return new THREE.ShaderMaterial({
    name: "oui3-outline",
    uniforms: {
      uWidth: { value: 0.01 },
      uColor: { value: c }
    },
    vertexShader,
    fragmentShader,
    side: THREE.BackSide
  });
}
function setOutlineWidth(material, figureRadius) {
  const r = Number.isFinite(figureRadius) && figureRadius > 0 ? figureRadius : 1;
  material.uniforms.uWidth.value = OUTLINE_WIDTH_RATIO * r;
}
function makeHullGeometry(geometry) {
  const positionsOnly = new THREE.BufferGeometry();
  const position = geometry.getAttribute("position");
  if (position) positionsOnly.setAttribute("position", position.clone());
  if (geometry.index) positionsOnly.setIndex(geometry.index.clone());
  const merged = mergeVertices(positionsOnly, 1e-4);
  positionsOnly.dispose();
  merged.computeVertexNormals();
  return merged;
}
function attachOutline(mesh, geometryKey, ctx) {
  const figure2 = ctx.figure;
  if (!figure2 || !figure2.outline.enabled) return null;
  const source = mesh.geometry;
  const hullGeometry = ctx.geometries.get(`outline:${geometryKey}`, () => makeHullGeometry(source));
  const hull = new THREE.Mesh(hullGeometry, figure2.outline.material);
  hull.name = "outline";
  hull.raycast = () => {
  };
  hull.userData.oui3NoBounds = true;
  hull.userData.oui3Outline = true;
  hull.userData.oui3GeometryKey = geometryKey;
  hull.renderOrder = mesh.renderOrder - 1;
  mesh.add(hull);
  return hull;
}
var DEFAULT_DIRECTION = new THREE.Vector3(0.55, 0.42, 1).normalize();
function fitCamera(camera, box, aspect, margin = 1.25, lookFrom, options = {}) {
  const fitBox = options.spinning ? sweptBox(box) : box;
  const target = fitBox.getCenter(new THREE.Vector3());
  const vFov = THREE.MathUtils.degToRad(camera.fov);
  const safeAspect = Number.isFinite(aspect) && aspect > 0 ? aspect : 1;
  const tanV = Math.tan(vFov / 2);
  const tanH = tanV * safeAspect;
  const direction = lookFrom ? camera.position.clone().sub(lookFrom) : DEFAULT_DIRECTION.clone();
  if (direction.lengthSq() < 1e-12) direction.copy(DEFAULT_DIRECTION);
  direction.normalize();
  const back = direction;
  const worldUp = Math.abs(back.y) > 0.999 ? new THREE.Vector3(0, 0, -1) : new THREE.Vector3(0, 1, 0);
  const right = new THREE.Vector3().crossVectors(worldUp, back).normalize();
  const up = new THREE.Vector3().crossVectors(back, right).normalize();
  const fitPoints = !options.spinning && options.points && options.points.length > 0 ? options.points : corners(fitBox);
  let distance = 0;
  const rel = new THREE.Vector3();
  for (const c of fitPoints) {
    rel.subVectors(c, target);
    const x = Math.abs(rel.dot(right));
    const y = Math.abs(rel.dot(up));
    const z3 = rel.dot(back);
    distance = Math.max(distance, z3 + x * margin / tanH, z3 + y * margin / tanV);
  }
  const radius = Math.max(fitBox.getSize(rel).length() / 2, 1e-3);
  distance = Math.max(distance, radius * 1.05);
  return {
    position: target.clone().addScaledVector(direction, distance),
    target
  };
}
function sweptBox(box) {
  let r = 0;
  for (const x of [box.min.x, box.max.x]) for (const z3 of [box.min.z, box.max.z]) r = Math.max(r, Math.hypot(x, z3));
  return new THREE.Box3(new THREE.Vector3(-r, box.min.y, -r), new THREE.Vector3(r, box.max.y, r));
}
function corners(box) {
  const out = [];
  for (const x of [box.min.x, box.max.x]) for (const y of [box.min.y, box.max.y]) for (const z3 of [box.min.z, box.max.z]) out.push(new THREE.Vector3(x, y, z3));
  return out;
}
function measureParts(root, ignoreRotation = true) {
  const swapped = [];
  root.traverse((obj) => {
    const target = obj.userData.oui3TargetScale;
    if (target && !obj.scale.equals(target)) {
      swapped.push({
        obj,
        scale: obj.scale.clone()
      });
      obj.scale.copy(target);
    }
  });
  const rotation = root.rotation.clone();
  if (ignoreRotation) root.rotation.set(0, 0, 0);
  root.updateMatrixWorld(true);
  const box = new THREE.Box3();
  root.traverseVisible((obj) => {
    if (obj.userData.oui3NoBounds) return;
    const mesh = obj;
    if (!mesh.geometry) return;
    if (!mesh.geometry.boundingBox) mesh.geometry.computeBoundingBox();
    const local = mesh.geometry.boundingBox;
    if (!local || local.isEmpty()) return;
    box.union(local.clone().applyMatrix4(mesh.matrixWorld));
  });
  root.rotation.copy(rotation);
  for (const { obj, scale } of swapped) obj.scale.copy(scale);
  root.updateMatrixWorld(true);
  return box;
}
function measurePartCorners(root, ignoreRotation = true) {
  const swapped = [];
  root.traverse((obj) => {
    const target = obj.userData.oui3TargetScale;
    if (target && !obj.scale.equals(target)) {
      swapped.push({
        obj,
        scale: obj.scale.clone()
      });
      obj.scale.copy(target);
    }
  });
  const rotation = root.rotation.clone();
  if (ignoreRotation) root.rotation.set(0, 0, 0);
  root.updateMatrixWorld(true);
  const pts = [];
  root.traverseVisible((obj) => {
    if (obj.userData.oui3NoBounds) return;
    const mesh = obj;
    if (!mesh.geometry) return;
    if (!mesh.geometry.boundingBox) mesh.geometry.computeBoundingBox();
    const local = mesh.geometry.boundingBox;
    if (!local || local.isEmpty()) return;
    for (const c of corners(local)) pts.push(c.applyMatrix4(mesh.matrixWorld));
  });
  root.rotation.copy(rotation);
  for (const { obj, scale } of swapped) obj.scale.copy(scale);
  root.updateMatrixWorld(true);
  return pts;
}
function applySpin(obj, revPer10s, axis, loop) {
  if (!Number.isFinite(revPer10s) || revPer10s === 0 || prefersReducedMotion()) return () => {
  };
  const speed = Math.PI * 2 * revPer10s / 1e4;
  return loop.animate((dt) => {
    obj.rotation[axis] += speed * dt;
    return true;
  });
}
function applyExplode(group, amount) {
  const a = Number.isFinite(amount) ? Math.min(1, Math.max(0, amount)) : 0;
  const children2 = group.children.filter((c) => !c.userData.oui3NoBounds);
  for (const child of children2) {
    if (!child.userData.oui3Rest) child.userData.oui3Rest = child.position.clone();
    child.userData.oui3Offset = void 0;
    child.position.copy(child.userData.oui3Rest);
  }
  if (a === 0) return;
  group.updateMatrixWorld(true);
  const toLocal = new THREE.Matrix4().copy(group.matrixWorld).invert();
  const all = new THREE.Box3();
  const centres = children2.map((child) => {
    const box = measureParts(child, false).applyMatrix4(toLocal);
    if (box.isEmpty()) return null;
    all.union(box);
    return box.getCenter(new THREE.Vector3());
  });
  if (all.isEmpty()) return;
  const centre2 = all.getCenter(new THREE.Vector3());
  const radius = all.getBoundingSphere(new THREE.Sphere()).radius;
  children2.forEach((child, i) => {
    const c = centres[i];
    if (!c) return;
    const dir = c.clone().sub(centre2);
    if (dir.lengthSq() < 1e-12) return;
    const offset = dir.normalize().multiplyScalar(a * radius);
    child.userData.oui3Offset = offset;
    child.position.copy(child.userData.oui3Rest).add(offset);
  });
}
var PULSE_MS = 1600;
var PULSE_PEAK = 0.6;
function applyPulse(getMaterial, getBase, loop) {
  let t = 0;
  const write = (extra) => {
    const m = getMaterial();
    const base = getBase();
    if (!m || !base || !m.emissive || !base.emissive) return;
    const baseColor = base.emissive;
    const black = baseColor.r === 0 && baseColor.g === 0 && baseColor.b === 0;
    const glow = base.color;
    m.emissive.copy(black && glow ? glow : baseColor);
    m.emissiveIntensity = (black ? 0 : base.emissiveIntensity ?? 1) + extra;
  };
  const restore = () => {
    const m = getMaterial();
    const base = getBase();
    if (!m || !base || m === base || !m.emissive || !base.emissive) return;
    m.emissive.copy(base.emissive);
    m.emissiveIntensity = base.emissiveIntensity ?? 1;
  };
  if (prefersReducedMotion()) {
    write(PULSE_PEAK / 2);
    loop.invalidate();
    return restore;
  }
  const stop = loop.animate((dt) => {
    t = (t + dt) % PULSE_MS;
    write(PULSE_PEAK * Math.sin(Math.PI * t / PULSE_MS) ** 2);
    return true;
  });
  return () => {
    stop();
    restore();
    loop.invalidate();
  };
}
var BEVEL_STEPS = 4;
function roundProfileCorners(outline, roundedIndices, bevel) {
  if (!(bevel > 1e-5)) return outline.map(([r, y]) => [r, y]);
  const rounded = new Set(roundedIndices);
  const out = [];
  for (let i = 0; i < outline.length; i++) {
    const corner = outline[i];
    if (!rounded.has(i) || i === 0 || i === outline.length - 1) {
      out.push([corner[0], corner[1]]);
      continue;
    }
    const prev = outline[i - 1];
    const next = outline[i + 1];
    const ax = prev[0] - corner[0];
    const ay = prev[1] - corner[1];
    const bx = next[0] - corner[0];
    const by = next[1] - corner[1];
    const la = Math.hypot(ax, ay) || 1;
    const lb = Math.hypot(bx, by) || 1;
    const b = Math.min(bevel, la * 0.45, lb * 0.45);
    const sx = corner[0] + ax / la * b;
    const sy = corner[1] + ay / la * b;
    const ex = corner[0] + bx / lb * b;
    const ey = corner[1] + by / lb * b;
    for (let step2 = 0; step2 <= BEVEL_STEPS; step2++) {
      const t = step2 / BEVEL_STEPS;
      const u = 1 - t;
      out.push([Math.max(0, u * u * sx + 2 * u * t * corner[0] + t * t * ex), u * u * sy + 2 * u * t * corner[1] + t * t * ey]);
    }
  }
  return out;
}
function splitSharpProfileCorners(points) {
  if (points.length <= 2) return points.map(([r, y]) => new THREE.Vector2(Math.max(0, r), y));
  const out = [new THREE.Vector2(Math.max(0, points[0][0]), points[0][1])];
  const cosThreshold = Math.cos(THREE.MathUtils.degToRad(25));
  for (let i = 1; i < points.length - 1; i++) {
    const prev = points[i - 1];
    const curr = points[i];
    const next = points[i + 1];
    const ux = curr[0] - prev[0];
    const uy = curr[1] - prev[1];
    const vx = next[0] - curr[0];
    const vy = next[1] - curr[1];
    const lu = Math.hypot(ux, uy);
    const lv = Math.hypot(vx, vy);
    const v = new THREE.Vector2(Math.max(0, curr[0]), curr[1]);
    out.push(v);
    if (lu > 1e-6 && lv > 1e-6 && (ux * vx + uy * vy) / (lu * lv) < cosThreshold) out.push(v.clone());
  }
  const last = points[points.length - 1];
  out.push(new THREE.Vector2(Math.max(0, last[0]), last[1]));
  return out;
}
function revolveClosedProfile(closedRing, options) {
  const arcDeg = Math.min(360, Math.max(1, options.arc ?? 360));
  const startDeg = options.arcStart ?? (arcDeg < 360 ? (360 - arcDeg) / 2 : 0);
  const phiStart = THREE.MathUtils.degToRad(startDeg);
  const phiLength = THREE.MathUtils.degToRad(arcDeg);
  const segs = Math.max(3, Math.round(options.segments * arcDeg / 360));
  const lathePoints = splitSharpProfileCorners(closedRing);
  const body = new THREE.LatheGeometry(lathePoints, segs, phiStart, phiLength);
  if (arcDeg >= 359.999) return body;
  const polygon = closedRing.slice(0, -1).filter(([r], idx, arr) => {
    const prev = arr[(idx - 1 + arr.length) % arr.length];
    return Math.hypot(r - prev[0], closedRing[idx][1] - prev[1]) > 1e-6;
  });
  if (polygon.length < 3) return body;
  const contour = polygon.map(([r, y]) => new THREE.Vector2(Math.max(0, r), y));
  let area2 = 0;
  for (let i = 0; i < contour.length; i++) {
    const a = contour[i];
    const b = contour[(i + 1) % contour.length];
    area2 += a.x * b.y - b.x * a.y;
  }
  if (Math.abs(area2) < 1e-9) return body;
  if (area2 < 0) contour.reverse();
  const faces = THREE.ShapeUtils.triangulateShape(contour, []);
  if (!faces.length) return body;
  const startCap = buildCutCap(contour, faces, phiStart, false);
  const endCap = buildCutCap(contour, faces, phiStart + phiLength, true);
  const merged = mergeGeometries([
    body,
    startCap,
    endCap
  ], false);
  body.dispose();
  startCap.dispose();
  endCap.dispose();
  return merged ?? new THREE.LatheGeometry(lathePoints, segs, phiStart, phiLength);
}
function buildCutCap(contour, faces, phi, reverse) {
  const sin = Math.sin(phi);
  const cos = Math.cos(phi);
  const nx = reverse ? cos : -cos;
  const nz = reverse ? -sin : sin;
  const positions = new Float32Array(contour.length * 3);
  const normals = new Float32Array(contour.length * 3);
  const uvs = new Float32Array(contour.length * 2);
  for (let i = 0; i < contour.length; i++) {
    const p = contour[i];
    positions[i * 3] = p.x * sin;
    positions[i * 3 + 1] = p.y;
    positions[i * 3 + 2] = p.x * cos;
    normals[i * 3] = nx;
    normals[i * 3 + 1] = 0;
    normals[i * 3 + 2] = nz;
    uvs[i * 2] = p.x;
    uvs[i * 2 + 1] = p.y;
  }
  const indices = [];
  for (const tri of faces) if (reverse) indices.push(tri[0], tri[2], tri[1]);
  else indices.push(tri[0], tri[1], tri[2]);
  const g = new THREE.BufferGeometry();
  g.setAttribute("position", new THREE.BufferAttribute(positions, 3));
  g.setAttribute("normal", new THREE.BufferAttribute(normals, 3));
  g.setAttribute("uv", new THREE.BufferAttribute(uvs, 2));
  g.setIndex(indices);
  return g;
}
function mirrorGeometry(source, signs) {
  const g = source.clone();
  const [sx, sy, sz] = signs;
  const pos = g.getAttribute("position");
  if (pos) {
    const p = pos.clone();
    for (let i = 0; i < p.count; i++) p.setXYZ(i, p.getX(i) * sx, p.getY(i) * sy, p.getZ(i) * sz);
    g.setAttribute("position", p);
  }
  const norm = g.getAttribute("normal");
  if (norm) {
    const n = norm.clone();
    for (let i = 0; i < n.count; i++) n.setXYZ(i, n.getX(i) * sx, n.getY(i) * sy, n.getZ(i) * sz);
    g.setAttribute("normal", n);
  }
  if (sx * sy * sz < 0) {
    if (g.index) {
      const idx = g.index.clone();
      const arr = idx.array;
      for (let i = 0; i + 2 < arr.length; i += 3) {
        const tmp = arr[i + 1];
        arr[i + 1] = arr[i + 2];
        arr[i + 2] = tmp;
      }
      g.setIndex(idx);
    } else if (pos) for (const name of Object.keys(g.attributes)) {
      const attr = g.getAttribute(name);
      if (!attr || !("setX" in attr)) continue;
      const copy = attr.clone();
      const size = copy.itemSize;
      const arr = copy.array;
      for (let v = 0; v + 2 < copy.count; v += 3) for (let c = 0; c < size; c++) {
        const a = (v + 1) * size + c;
        const b = (v + 2) * size + c;
        const tmp = arr[a];
        arr[a] = arr[b];
        arr[b] = tmp;
      }
      g.setAttribute(name, copy);
    }
  }
  g.computeBoundingBox();
  g.computeBoundingSphere();
  return g;
}
var vec3Schema = z2.tuple([
  z2.number(),
  z2.number(),
  z2.number()
]);
var vec2Schema = z2.tuple([z2.number(), z2.number()]);
tagSchemaId(vec3Schema, "Vec3");
tagSchemaId(vec2Schema, "Vec2");
var mirrorAxisSchema = z2.enum([
  "x",
  "y",
  "z"
]);
var cutAxisSchema = z2.enum([
  "x",
  "-x",
  "y",
  "-y",
  "z",
  "-z"
]);
var partOptionsSchema = z2.object({
  /** Rotation in degrees about x, y, z. */
  rotate: vec3Schema.optional(),
  /** Uniform scale, or per-axis. */
  scale: z2.union([z2.number(), vec3Schema]).optional(),
  /** Rounded edges radius (Box, Cyl, Extrude, Gear). */
  bevel: z2.number().optional(),
  /** Reflect across parent plane(s) ("x", "y", "z" or ["x", "z"]) to add symmetric twin(s). */
  mirror: z2.union([mirrorAxisSchema, z2.array(mirrorAxisSchema)]).optional(),
  /** Slice away one half ("z" removes the front +z half; cutAt shifts the cut plane). */
  cut: cutAxisSchema.optional(),
  /** Coordinate along the cut axis where the cut plane sits (default 0). */
  cutAt: z2.number().optional(),
  /** The part's name, sent with its onClick action. */
  name: z2.string().optional(),
  hidden: z2.boolean().optional(),
  /** 0..1; below 1 the part is see-through. */
  opacity: z2.number().optional(),
  /** Gently glow to draw attention. */
  pulse: z2.boolean().optional(),
  /** The ink outline (default true). */
  outline: z2.boolean().optional()
});
var partTail = {
  at: vec3Schema.optional(),
  mat: z2.string().optional(),
  options: partOptionsSchema.optional(),
  onClick: action().optional()
};
var SIZE_MIN = 1e-3;
var SIZE_MAX = 1e3;
var POSITION_MAX = 1e4;
var clamp$1 = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
function readNumber(value, fallback, min = -Infinity, max = Infinity) {
  if (value === void 0 || value === null) return {
    value: fallback,
    invalid: false
  };
  if (typeof value !== "number" || !Number.isFinite(value)) return {
    value: fallback,
    invalid: true
  };
  const c = clamp$1(value, min, max);
  return {
    value: c,
    invalid: c !== value
  };
}
function readVec3(value, fallback, min = -Infinity, max = Infinity) {
  if (value === void 0 || value === null) return {
    value: [...fallback],
    invalid: false
  };
  if (!Array.isArray(value)) return {
    value: [...fallback],
    invalid: true
  };
  let invalid = value.length !== 3;
  return {
    value: fallback.map((f2, i) => {
      const r = readNumber(value[i], f2, min, max);
      if (r.invalid || value[i] === void 0) invalid = true;
      return r.value;
    }),
    invalid
  };
}
function readSize(value, fallback) {
  return readVec3(value, fallback, SIZE_MIN, SIZE_MAX);
}
function readSizeNumber(value, fallback) {
  return readNumber(value, fallback, SIZE_MIN, SIZE_MAX);
}
function readOptions(schema, value) {
  if (value === void 0 || value === null) return {
    value: {},
    invalid: false
  };
  if (typeof value !== "object" || Array.isArray(value)) return {
    value: {},
    invalid: true
  };
  const out = {};
  let invalid = false;
  for (const [key, field] of Object.entries(schema.shape)) {
    const v = value[key];
    if (v === void 0) continue;
    const parsed = field.safeParse(v);
    if (parsed.success) out[key] = parsed.data;
    else invalid = true;
  }
  return {
    value: out,
    invalid
  };
}
var warned = /* @__PURE__ */ new WeakMap();
function warnInvalid(ctx, component, what) {
  if (ctx.view.isStreaming) return;
  let set = warned.get(ctx.view);
  if (!set) warned.set(ctx.view, set = /* @__PURE__ */ new Set());
  const key = `${component}:${what}`;
  if (set.has(key)) return;
  set.add(key);
  console.warn(`[threejs-lang] ${component}: invalid ${what}; using a default or clamped value.`);
}
function createPart(component, mesh) {
  const root = new THREE.Group();
  root.name = component;
  if (mesh) root.add(mesh);
  const part = {
    root,
    mesh,
    mirrors: [],
    cutLocalPlane: null,
    cutWorldPlane: null,
    cutStop: null,
    hull: null,
    edges: null,
    geometryKey: null,
    baseMaterial: null,
    ownMaterial: null,
    opacity: 1,
    fade: 1,
    entering: false,
    options: {},
    component,
    click: null,
    cleanups: [],
    pulsing: false,
    pulseStop: null
  };
  root.userData.oui3Part = part;
  return part;
}
function setGeometry(part, ctx, key, make) {
  if (!part.mesh || part.geometryKey === key) return false;
  const geometry = ctx.geometries.get(key, make);
  const old = part.geometryKey;
  part.mesh.geometry = geometry;
  part.geometryKey = key;
  if (old) ctx.geometries.release(old);
  syncOutline(part, ctx);
  return true;
}
function clearGeometry(part, ctx) {
  if (!part.mesh || !part.geometryKey) return;
  ctx.geometries.release(part.geometryKey);
  part.geometryKey = null;
  part.mesh.geometry = EMPTY_GEOMETRY;
  syncOutline(part, ctx);
}
var EMPTY_GEOMETRY = new THREE.BufferGeometry();
function applyPartCommon(part, props, ctx, prev, options = readOptions(partOptionsSchema, props.options).value) {
  const { root, component } = part;
  part.options = options;
  const at = readVec3(props.at, [
    0,
    0,
    0
  ], -POSITION_MAX, POSITION_MAX);
  if (at.invalid && props.at !== void 0) warnInvalid(ctx, component, "position (at)");
  const rot = readVec3(options.rotate, [
    0,
    0,
    0
  ]);
  const scale = readScale(options.scale);
  if (scale.invalid) warnInvalid(ctx, component, "scale");
  const target = new THREE.Vector3(...scale.value);
  const transformChanged = !root.userData.oui3Rest?.equals(new THREE.Vector3(...at.value)) || !sameRotation(root.rotation, rot.value) || !root.userData.oui3TargetScale?.equals(target) || root.visible === !!options.hidden;
  const rest = new THREE.Vector3(...at.value);
  root.userData.oui3Rest = rest;
  root.position.copy(rest);
  const offset = root.userData.oui3Offset;
  if (offset) root.position.add(offset);
  root.rotation.set(THREE.MathUtils.degToRad(rot.value[0]), THREE.MathUtils.degToRad(rot.value[1]), THREE.MathUtils.degToRad(rot.value[2]));
  root.userData.oui3TargetScale = target;
  if (!part.entering) root.scale.copy(target);
  root.visible = !options.hidden;
  if (part.mesh) {
    if (props.mat !== prev.mat || !part.baseMaterial) {
      const spec = typeof props.mat === "string" ? props.mat : void 0;
      const halfTyped = ctx.view.isStreaming && !!spec && !parseMaterial(spec);
      if (!halfTyped || !part.baseMaterial) part.baseMaterial = ctx.materials.get(halfTyped ? void 0 : spec);
    }
    const opacity = readNumber(options.opacity, 1, 0, 1);
    if (opacity.invalid) warnInvalid(ctx, component, "opacity");
    part.opacity = opacity.value;
    syncCut(part, options.cut, options.cutAt, ctx);
    const wantPulse = !!options.pulse && !ctx.inTemplate;
    if (!wantPulse && part.pulseStop) {
      part.pulseStop();
      part.pulseStop = null;
    }
    part.pulsing = wantPulse;
    refreshMaterial(part);
    if (wantPulse && !part.pulseStop) part.pulseStop = applyPulse(() => part.ownMaterial, () => part.baseMaterial, ctx.loop);
    syncOutline(part, ctx);
    if (syncMirrors(part, options.mirror, target, ctx)) ctx.figure?.boundsChanged();
  }
  if (props.onClick != null && ctx.figure) {
    part.click = {
      action: props.onClick,
      name: options.name,
      ctx
    };
    ensureClicks(ctx.figure);
  } else part.click = null;
  if (transformChanged) ctx.figure?.boundsChanged();
}
function sameRotation(e, deg) {
  const r = deg.map((d) => THREE.MathUtils.degToRad(d));
  return Math.abs(e.x - r[0]) < 1e-9 && Math.abs(e.y - r[1]) < 1e-9 && Math.abs(e.z - r[2]) < 1e-9;
}
function readScale(value) {
  if (typeof value === "number") {
    const r = readNumber(value, 1, SIZE_MIN, SIZE_MAX);
    return {
      value: [
        r.value,
        r.value,
        r.value
      ],
      invalid: r.invalid
    };
  }
  return readVec3(value, [
    1,
    1,
    1
  ], SIZE_MIN, SIZE_MAX);
}
function refreshMaterial(part) {
  const mesh = part.mesh;
  const base = part.baseMaterial;
  if (!mesh || !base) return;
  const alpha = part.opacity * part.fade;
  const hasCut = part.cutWorldPlane !== null;
  if (!(alpha < 1 || part.pulsing || hasCut || !!part.root.userData.oui3NeedsOwnMaterial)) {
    if (part.ownMaterial) {
      part.ownMaterial.dispose();
      part.ownMaterial = null;
    }
    mesh.material = base;
    for (const twin of part.mirrors) twin.mesh.material = base;
    return;
  }
  if (!part.ownMaterial || part.ownMaterial.userData.oui3Source !== base) {
    part.ownMaterial?.dispose();
    part.ownMaterial = base.clone();
    part.ownMaterial.userData.oui3Source = base;
    part.ownMaterial.onBeforeCompile = base.onBeforeCompile;
    part.ownMaterial.customProgramCacheKey = base.customProgramCacheKey;
  }
  const own = part.ownMaterial;
  if (part.root.userData.oui3DoubleSide || hasCut) own.side = THREE.DoubleSide;
  else own.side = base.side;
  own.clippingPlanes = hasCut && part.cutWorldPlane ? [part.cutWorldPlane] : null;
  own.transparent = alpha < 1 || base.transparent;
  own.opacity = alpha * base.opacity;
  own.depthWrite = alpha >= 1 && base.depthWrite;
  own.needsUpdate = true;
  mesh.material = own;
  for (const twin of part.mirrors) twin.mesh.material = own;
}
function syncOutline(part, ctx) {
  const mesh = part.mesh;
  if (!mesh) return;
  syncEdges(part, ctx);
  const want = outlineApplies(part, ctx.figure);
  const key = part.geometryKey;
  const hullKey = part.hull?.userData.oui3GeometryKey;
  if (part.hull && (!want || hullKey !== key)) {
    part.hull.removeFromParent();
    if (hullKey) ctx.geometries.release(`outline:${hullKey}`);
    part.hull = null;
  }
  if (want && !part.hull && key) {
    part.hull = attachOutline(mesh, key, ctx);
    if (part.hull) part.hull.visible = !part.entering;
  }
  for (const twin of part.mirrors) syncTwinOutline(twin, want, part.entering, ctx);
}
function syncEdges(part, ctx) {
  const mesh = part.mesh;
  const want = edgesApply(part, ctx.figure);
  const key = part.geometryKey;
  const edgesKey = part.edges?.userData.oui3GeometryKey;
  if (part.edges && (!want || edgesKey !== key)) removeEdges(part, ctx);
  if (want && !part.edges && key) {
    const source = mesh.geometry;
    const geometry = ctx.geometries.get(`edges:${key}`, () => new THREE.EdgesGeometry(source, 25));
    const material = new THREE.LineBasicMaterial({
      transparent: true,
      opacity: 0.6,
      depthWrite: false
    });
    const edges = new THREE.LineSegments(geometry, material);
    edges.name = "edges";
    edges.raycast = () => {
    };
    edges.userData.oui3NoBounds = true;
    edges.userData.oui3GeometryKey = key;
    edges.visible = !part.entering;
    mesh.add(edges);
    part.edges = edges;
  }
  if (part.edges) {
    const base = part.baseMaterial?.color;
    const colour = part.edges.material.color;
    colour.set(EDGE_INK);
    if (base) colour.lerp(base, 0.45);
  }
}
var EDGE_INK = new THREE.Color("#2b2a28");
function removeEdges(part, ctx) {
  const edges = part.edges;
  if (!edges) return;
  const key = edges.userData.oui3GeometryKey;
  edges.removeFromParent();
  edges.material.dispose();
  if (key) ctx.geometries.release(`edges:${key}`);
  part.edges = null;
}
function edgesApply(part, figure2) {
  if (part.root.userData.oui3NoOutline || part.root.userData.oui3NoEdges) return false;
  if (!figure2 || !figure2.outline.enabled || part.options.outline === false) return false;
  const kind = part.baseMaterial?.userData.oui3Kind;
  if (kind === "ghost") return true;
  if (kind === "glow" || kind === "wire") return false;
  if (part.baseMaterial?.userData.oui3Preset === "glass") return false;
  return part.opacity < 1;
}
function outlineApplies(part, figure2) {
  if (part.root.userData.oui3NoOutline) return false;
  if (!figure2 || !figure2.outline.enabled || part.options.outline === false) return false;
  if (part.opacity < 1 || part.cutWorldPlane !== null) return false;
  const kind = part.baseMaterial?.userData.oui3Kind;
  if (kind === "glow" || kind === "wire" || kind === "ghost") return false;
  if (part.baseMaterial?.userData.oui3Preset === "glass") return false;
  return true;
}
function parseCutPlane(cut, cutAt) {
  if (!cut) return null;
  const at = typeof cutAt === "number" && Number.isFinite(cutAt) ? cutAt : 0;
  const sign = cut.startsWith("-") ? -1 : 1;
  const coord = cut.replace("-", "");
  const normal = new THREE.Vector3();
  normal[coord] = -sign;
  return new THREE.Plane(normal, sign * at);
}
function syncCut(part, cut, cutAt, ctx) {
  const localPlane = parseCutPlane(cut, cutAt);
  if (!localPlane) {
    part.cutStop?.();
    part.cutStop = null;
    part.cutLocalPlane = null;
    part.cutWorldPlane = null;
    return;
  }
  part.cutLocalPlane = localPlane;
  if (!part.cutWorldPlane) part.cutWorldPlane = new THREE.Plane();
  const updateWorldPlane = () => {
    if (!part.cutLocalPlane || !part.cutWorldPlane) return;
    if (ctx.figure) {
      ctx.figure.root.updateWorldMatrix(true, false);
      part.cutWorldPlane.copy(part.cutLocalPlane).applyMatrix4(ctx.figure.root.matrixWorld);
    } else part.cutWorldPlane.copy(part.cutLocalPlane);
  };
  updateWorldPlane();
  if (!part.cutStop && ctx.figure) part.cutStop = ctx.figure.onRender(updateWorldPlane);
}
function mirrorReflections(mirror) {
  if (!mirror) return [];
  const axes = [...new Set(Array.isArray(mirror) ? mirror : [mirror])];
  const out = [];
  for (let mask = 1; mask < 1 << axes.length; mask++) {
    const s = [
      1,
      1,
      1
    ];
    axes.forEach((axis, bit) => {
      if (mask & 1 << bit) s["xyz".indexOf(axis)] = -1;
    });
    out.push(s);
  }
  return out;
}
function syncTwinOutline(twin, want, entering, ctx) {
  const hullKey = twin.hull?.userData.oui3GeometryKey;
  if (twin.hull && (!want || hullKey !== twin.geometryKey)) {
    twin.hull.removeFromParent();
    if (hullKey) ctx.geometries.release(`outline:${hullKey}`);
    twin.hull = null;
  }
  if (want && !twin.hull) {
    twin.hull = attachOutline(twin.mesh, twin.geometryKey, ctx);
    if (twin.hull) twin.hull.visible = !entering;
  }
}
function disposeTwin(twin, ctx) {
  if (twin.hull) {
    const hullKey = twin.hull.userData.oui3GeometryKey;
    twin.hull.removeFromParent();
    if (hullKey) ctx.geometries.release(`outline:${hullKey}`);
    twin.hull = null;
  }
  twin.mesh.removeFromParent();
  ctx.geometries.release(twin.geometryKey);
}
function syncMirrors(part, mirror, targetScale, ctx) {
  const reflections = part.mesh && part.geometryKey ? mirrorReflections(mirror) : [];
  let changed = reflections.length !== part.mirrors.length;
  while (part.mirrors.length > reflections.length) {
    disposeTwin(part.mirrors.pop(), ctx);
    changed = true;
  }
  if (!reflections.length || !part.mesh || !part.geometryKey) return changed;
  const rest = part.root.userData.oui3Rest ?? part.root.position;
  const safeScale = new THREE.Vector3(Math.max(targetScale.x, SIZE_MIN), Math.max(targetScale.y, SIZE_MIN), Math.max(targetScale.z, SIZE_MIN));
  const tRoot = new THREE.Matrix4().compose(rest, part.root.quaternion, safeScale);
  const tRootInv = tRoot.clone().invert();
  part.mesh.updateMatrix();
  const tMesh = tRoot.clone().multiply(part.mesh.matrix);
  const wantOutline = outlineApplies(part, ctx.figure);
  reflections.forEach((signs, i) => {
    const mKey = `mirror:${signs.join(",")}:${part.geometryKey}`;
    let twin = part.mirrors[i];
    if (!twin) {
      const mesh = new THREE.Mesh();
      mesh.name = `${part.component}-mirror`;
      mesh.matrixAutoUpdate = false;
      part.root.add(mesh);
      twin = {
        signs,
        mesh,
        geometryKey: "",
        hull: null
      };
      part.mirrors[i] = twin;
      changed = true;
    }
    if (twin.geometryKey !== mKey) {
      const source = part.mesh.geometry;
      const g = ctx.geometries.get(mKey, () => mirrorGeometry(source, signs));
      if (twin.geometryKey) ctx.geometries.release(twin.geometryKey);
      twin.mesh.geometry = g;
      twin.geometryKey = mKey;
      twin.signs = signs;
      changed = true;
    }
    twin.mesh.material = part.mesh.material;
    const m = new THREE.Matrix4().makeScale(signs[0], signs[1], signs[2]);
    const localMatrix = tRootInv.clone().multiply(m).multiply(tMesh).multiply(m);
    if (!twin.mesh.matrix.equals(localMatrix)) {
      twin.mesh.matrix.copy(localMatrix);
      changed = true;
    }
    syncTwinOutline(twin, wantOutline, part.entering, ctx);
  });
  return changed;
}
var ENTER_MS = 250;
function enterAnimation(part, ctx) {
  if (ctx.inTemplate) return;
  if (ctx.enterAnimation === false) return;
  part.entering = true;
  part.fade = 0;
  part.root.scale.setScalar(1e-3);
  const stop = tween(ctx.loop, {
    from: 0,
    to: 1,
    ms: ENTER_MS,
    onUpdate(t) {
      const target = part.root.userData.oui3TargetScale;
      part.root.scale.copy(target ?? new THREE.Vector3(1, 1, 1)).multiplyScalar(Math.max(t, 1e-3));
      part.fade = t;
      refreshMaterial(part);
    },
    onDone() {
      part.entering = false;
      part.fade = 1;
      const target = part.root.userData.oui3TargetScale;
      if (target) part.root.scale.copy(target);
      refreshMaterial(part);
      if (part.hull) part.hull.visible = true;
      for (const twin of part.mirrors) if (twin.hull) twin.hull.visible = true;
      if (part.edges) part.edges.visible = true;
      ctx.loop.invalidate();
    }
  });
  part.cleanups.push(stop);
}
function disposePart(part, ctx) {
  for (const fn of part.cleanups.splice(0)) fn();
  part.cutStop?.();
  part.cutStop = null;
  part.cutLocalPlane = null;
  part.cutWorldPlane = null;
  part.pulseStop?.();
  part.pulseStop = null;
  while (part.mirrors.length) disposeTwin(part.mirrors.pop(), ctx);
  if (part.hull) {
    const hullKey = part.hull.userData.oui3GeometryKey;
    part.hull.removeFromParent();
    if (hullKey) ctx.geometries.release(`outline:${hullKey}`);
    part.hull = null;
  }
  removeEdges(part, ctx);
  if (part.geometryKey) ctx.geometries.release(part.geometryKey);
  part.geometryKey = null;
  part.ownMaterial?.dispose();
  part.ownMaterial = null;
  part.click = null;
  ctx.figure?.boundsChanged();
}
var clickManagers = /* @__PURE__ */ new WeakMap();
function ensureClicks(figure2) {
  if (clickManagers.has(figure2)) return;
  clickManagers.set(figure2, true);
  const el = figure2.element;
  let down = null;
  el.addEventListener("pointerdown", (e) => down = {
    x: e.clientX,
    y: e.clientY
  });
  el.addEventListener("pointerup", (e) => {
    const start = down;
    down = null;
    if (start && Math.hypot(e.clientX - start.x, e.clientY - start.y) >= 4) return;
    const click2 = pickPart(figure2, e.clientX, e.clientY)?.click;
    if (!click2 || click2.ctx.view.isStreaming) return;
    click2.ctx.view.triggerAction(click2.name ?? "", click2.ctx.formName, click2.action);
  });
}
function pickPart(figure2, clientX, clientY) {
  const rect = figure2.element.getBoundingClientRect();
  if (!(rect.width > 0) || !(rect.height > 0)) return null;
  const ndc = new THREE.Vector2((clientX - rect.left) / rect.width * 2 - 1, -((clientY - rect.top) / rect.height) * 2 + 1);
  const raycaster = new THREE.Raycaster();
  raycaster.setFromCamera(ndc, figure2.camera);
  const hits = raycaster.intersectObjects(figure2.root.children, true);
  for (const hit of hits) for (let o = hit.object; o; o = o.parent) {
    const part = o.userData.oui3Part;
    if (part?.click) return part;
  }
  return null;
}
var k = (n) => +n.toFixed(5);
function partComponent(name, optionsSchema, geometry, flags = {}) {
  return {
    kind: "object3d",
    create(ctx) {
      const part = createPart(name, new THREE.Mesh());
      if (flags.flat) {
        part.root.userData.oui3DoubleSide = true;
        part.root.userData.oui3NeedsOwnMaterial = true;
        part.root.userData.oui3NoOutline = true;
      }
      enterAnimation(part, ctx);
      return part;
    },
    update(part, props, ctx, prev) {
      const opts = readOptions(optionsSchema, props.options);
      if (opts.invalid) warnInvalid(ctx, name, "options");
      const warn = (what) => warnInvalid(ctx, name, what);
      const shape = geometry(props, opts.value, warn);
      let changed = false;
      if (shape) {
        changed = setGeometry(part, ctx, shape.key, shape.make);
        if (shape.orient) shape.orient(part.mesh);
        else part.mesh.rotation.set(0, 0, 0);
      } else if (part.geometryKey) {
        clearGeometry(part, ctx);
        changed = true;
      }
      applyPartCommon(part, props.at == null && shape?.at ? {
        ...props,
        at: shape.at
      } : props, ctx, prev, opts.value);
      if (changed) ctx.figure?.boundsChanged();
      ctx.loop.invalidate();
    },
    dispose(part, ctx) {
      disposePart(part, ctx);
    },
    node: (part) => part.root
  };
}
var Box = defineComponent2({
  name: "Box",
  props: z2.object({
    size: vec3Schema.optional(),
    ...partTail
  }),
  description: "A box [width, height, depth]; options.bevel rounds its edges. The workhorse for blocky bodies, slabs and panels.",
  component: partComponent("Box", partOptionsSchema, (props, options, warn) => {
    const size = readSize(props.size, [
      1,
      1,
      1
    ]);
    if (size.invalid && props.size !== void 0) warn("size");
    const [w, h, d] = size.value;
    const bevel = readNumber(options.bevel, 0, 0, 1e3).value;
    const radius = Math.min(bevel, Math.min(w, h, d) / 2);
    return {
      key: `box:${k(w)}:${k(h)}:${k(d)}:${k(radius)}`,
      make: () => radius > 0 ? new RoundedBoxGeometry(w, h, d, 4, radius) : new THREE.BoxGeometry(w, h, d)
    };
  })
});
var axisSchema = z2.enum([
  "x",
  "y",
  "z"
]);
var cylOptionsSchema = partOptionsSchema.extend({
  /** The axis the cylinder runs along (default y, upright). */
  axis: axisSchema.optional(),
  /** Top radius, for cones and tapers (default: the same as r). */
  rTop: z2.number().optional(),
  /** Inner hole radius, for hollow pipes, rings, sleeves and cutaway shells (default 0). */
  inner: z2.number().optional(),
  /** Sweep angle in degrees (1..360, default 360); e.g. 220 makes a solid cutaway housing. */
  arc: z2.number().optional(),
  /** Start angle in degrees for a partial arc (default: opens the cutaway toward +z). */
  arcStart: z2.number().optional(),
  /** Span between two 3D points [x,y,z] instead of setting h, at and axis manually. */
  from: vec3Schema.optional(),
  to: vec3Schema.optional(),
  /** Smoothness around (default 48). */
  segments: z2.number().optional()
});
var cylProps = z2.object({
  r: z2.number().optional(),
  h: z2.number().optional(),
  ...partTail,
  options: cylOptionsSchema.optional()
});
var UP_AXIS = new THREE.Vector3(0, 1, 0);
function orientToAxis(mesh, axis) {
  if (axis === "x") mesh.rotation.set(0, 0, -Math.PI / 2);
  else if (axis === "z") mesh.rotation.set(Math.PI / 2, 0, 0);
  else mesh.rotation.set(0, 0, 0);
}
var Cyl = defineComponent2({
  name: "Cyl",
  props: cylProps,
  description: "A cylinder of radius r and height h, upright on y (options: axis, rTop for cones/tapers, inner for hollow pipes/rings, arc < 360 for solid cutaway shells, bevel for rounded rims, from/to to span two 3D points).",
  component: partComponent("Cyl", cylOptionsSchema, (props, options, warn) => {
    const r = readSizeNumber(props.r, 0.5);
    let hVal = readSizeNumber(props.h, 1);
    if (r.invalid) warn("radius (r)");
    if (hVal.invalid) warn("height (h)");
    let spanDir = null;
    let midpoint;
    if (options.from && options.to) {
      const a = new THREE.Vector3(...readVec3(options.from, [
        0,
        0,
        0
      ]).value);
      const b = new THREE.Vector3(...readVec3(options.to, [
        0,
        1,
        0
      ]).value);
      const diff = b.clone().sub(a);
      const len = diff.length();
      if (len > 1e-6) {
        hVal = {
          value: len,
          invalid: false
        };
        spanDir = diff.divideScalar(len);
        const mid = a.add(b).multiplyScalar(0.5);
        midpoint = [
          mid.x,
          mid.y,
          mid.z
        ];
      }
    }
    const h = hVal.value;
    const rTop = readNumber(options.rTop, r.value, 0, 1e3).value;
    const segments = Math.round(readNumber(options.segments, 48, 3, 128).value);
    const maxOuter = Math.max(r.value, rTop);
    const inner = Math.min(readNumber(options.inner, 0, 0, 1e3).value, maxOuter * 0.98);
    const arc = readNumber(options.arc, 360, 1, 360).value;
    const arcStart = options.arcStart !== void 0 ? readNumber(options.arcStart, 0, -360, 360).value : void 0;
    const wallThickness = inner > 0 ? Math.max(1e-3, Math.min(r.value, rTop || r.value) - inner) : Math.min(r.value, rTop || r.value);
    const bevel = Math.min(readNumber(options.bevel, 0, 0, 1e3).value, wallThickness * 0.45, h * 0.45);
    const orient = (mesh) => {
      if (spanDir) mesh.quaternion.setFromUnitVectors(UP_AXIS, spanDir);
      else orientToAxis(mesh, options.axis);
    };
    if (!(inner > 1e-5) && !(bevel > 1e-5) && arc >= 359.999) return {
      key: `cyl:${k(r.value)}:${k(rTop)}:${k(h)}:${segments}`,
      make: () => new THREE.CylinderGeometry(rTop, r.value, h, segments),
      orient,
      at: midpoint
    };
    return {
      key: `cyl-cad:${k(r.value)}:${k(rTop)}:${k(inner)}:${k(h)}:${k(bevel)}:${k(arc)}:${arcStart === void 0 ? "auto" : k(arcStart)}:${segments}`,
      make: () => {
        let closedRing;
        if (inner > 1e-5) {
          const innerBottom = Math.min(inner, r.value * 0.98);
          const innerTop = rTop > inner ? Math.min(inner, rTop * 0.98) : Math.max(0, rTop * 0.8);
          closedRing = roundProfileCorners([
            [innerBottom, 0],
            [innerBottom, -h / 2],
            [r.value, -h / 2],
            [rTop, h / 2],
            [innerTop, h / 2],
            [innerBottom, 0]
          ], [
            1,
            2,
            3,
            4
          ], bevel);
        } else closedRing = roundProfileCorners([
          [0, -h / 2],
          [r.value, -h / 2],
          [rTop, h / 2],
          [0, h / 2],
          [0, -h / 2]
        ], rTop > 1e-5 ? [1, 2] : [1], bevel);
        return revolveClosedProfile(closedRing, {
          segments,
          arc,
          arcStart
        });
      },
      orient,
      at: midpoint
    };
  })
});
var sphereOptionsSchema = partOptionsSchema.extend({
  /** Inner cavity radius for hollow shells and layered cutaways (planets, cells, eyes). */
  inner: z2.number().optional(),
  /** Sweep angle in degrees (1..360, default 360); e.g. 260 slices out a solid cutaway wedge. */
  arc: z2.number().optional(),
  /** Starting angle in degrees for a partial arc. */
  arcStart: z2.number().optional(),
  /** Top hemisphere only (domes, caps, lenses, corneas). */
  dome: z2.boolean().optional(),
  /** Orientation axis for domes or cutaways (default y). */
  axis: axisSchema.optional()
});
var Sphere2 = defineComponent2({
  name: "Sphere",
  props: z2.object({
    r: z2.number().optional(),
    ...partTail,
    options: sphereOptionsSchema.optional()
  }),
  description: "A sphere of radius r: balls, joints, cells, atoms, planets (options: dome for a hemisphere cap, inner + arc < 360 for solid layered cutaways).",
  component: partComponent("Sphere", sphereOptionsSchema, (props, options, warn) => {
    const r = readSizeNumber(props.r, 0.5);
    if (r.invalid) warn("radius (r)");
    const inner = Math.min(readNumber(options.inner, 0, 0, 1e3).value, r.value * 0.98);
    const arc = readNumber(options.arc, 360, 1, 360).value;
    const arcStart = options.arcStart !== void 0 ? readNumber(options.arcStart, 0, -360, 360).value : void 0;
    const dome = options.dome === true;
    if (!(inner > 1e-5) && !dome && arc >= 359.999) return {
      key: `sphere:${k(r.value)}`,
      make: () => new THREE.SphereGeometry(r.value, 48, 32),
      orient: (mesh) => orientToAxis(mesh, options.axis)
    };
    return {
      key: `sphere-cad:${k(r.value)}:${k(inner)}:${dome ? 1 : 0}:${k(arc)}:${arcStart === void 0 ? "auto" : k(arcStart)}`,
      make: () => {
        const steps2 = dome ? 16 : 32;
        const startLat = dome ? 0 : -Math.PI / 2;
        const endLat = Math.PI / 2;
        const ring = [];
        for (let i = 0; i <= steps2; i++) {
          const lat = startLat + (endLat - startLat) * i / steps2;
          ring.push([Math.max(0, r.value * Math.cos(lat)), r.value * Math.sin(lat)]);
        }
        if (inner > 1e-5) for (let i = steps2; i >= 0; i--) {
          const lat = startLat + (endLat - startLat) * i / steps2;
          ring.push([Math.max(0, inner * Math.cos(lat)), inner * Math.sin(lat)]);
        }
        else if (dome) ring.push([0, 0]);
        ring.push([ring[0][0], ring[0][1]]);
        return revolveClosedProfile(ring, {
          segments: 48,
          arc,
          arcStart
        });
      },
      orient: (mesh) => orientToAxis(mesh, options.axis)
    };
  })
});
var torusOptionsSchema = partOptionsSchema.extend({
  /** Ring normal axis (default y: lies flat in x–z). */
  axis: axisSchema.optional(),
  /** Sweep angle in degrees (1..360, default 360) for arches, handles and C-rings. */
  arc: z2.number().optional()
});
var Torus = defineComponent2({
  name: "Torus",
  props: z2.object({
    r: z2.number().optional(),
    tube: z2.number().optional(),
    ...partTail,
    options: torusOptionsSchema.optional()
  }),
  description: "A ring (doughnut) of radius r and tube thickness `tube`, lying flat in x–z unless options.axis or rotate turns it (options.arc < 360 makes an arch or C-ring): rings, tyres, seals, coils, handles.",
  component: partComponent("Torus", torusOptionsSchema, (props, options, warn) => {
    const r = readSizeNumber(props.r, 0.5);
    const tube = readSizeNumber(props.tube, 0.15);
    if (r.invalid) warn("radius (r)");
    if (tube.invalid) warn("tube");
    const arc = readNumber(options.arc, 360, 1, 360).value;
    const arcRad = THREE.MathUtils.degToRad(arc);
    return {
      key: `torus:${k(r.value)}:${k(tube.value)}:${k(arc)}`,
      make: () => new THREE.TorusGeometry(r.value, tube.value, 24, 64, arcRad).rotateX(Math.PI / 2),
      orient: (mesh) => orientToAxis(mesh, options.axis)
    };
  })
});
var Plane2 = defineComponent2({
  name: "Plane",
  props: z2.object({
    size: vec2Schema.optional(),
    ...partTail
  }),
  description: "A flat rectangle [width, height] facing +z (rotate it to lay it down): floors, labels, screens, cut planes.",
  component: partComponent("Plane", partOptionsSchema, (props, _options, warn) => {
    const size = readSize(Array.isArray(props.size) ? [
      props.size[0],
      props.size[1],
      1
    ] : props.size, [
      1,
      1,
      1
    ]);
    if (size.invalid && props.size !== void 0) warn("size");
    const [w, h] = size.value;
    return {
      key: `plane:${k(w)}:${k(h)}`,
      make: () => new THREE.PlaneGeometry(w, h)
    };
  }, { flat: true })
});
var gearOptionsSchema = partOptionsSchema.extend({
  /** Axle axis (default z: faces the viewer; "x" or "y" mounts on horizontal/vertical shafts). */
  axis: axisSchema.optional(),
  /** Central axle hole radius (default 0). */
  hole: z2.number().optional(),
  /** Radial tooth height (default 0.14 × r). */
  tooth: z2.number().optional()
});
var gearProps = z2.object({
  r: z2.number().optional(),
  teeth: z2.number().optional(),
  depth: z2.number().optional(),
  ...partTail,
  options: gearOptionsSchema.optional()
});
function orientFromZ(mesh, axis) {
  if (axis === "x") mesh.rotation.set(0, Math.PI / 2, 0);
  else if (axis === "y") mesh.rotation.set(Math.PI / 2, 0, 0);
  else mesh.rotation.set(0, 0, 0);
}
var Gear = defineComponent2({
  name: "Gear",
  props: gearProps,
  description: "A toothed spur gear of outer radius r, tooth count `teeth` and thickness `depth` (options: axis, hole for an axle bore, bevel): any toothed wheel.",
  component: partComponent("Gear", gearOptionsSchema, (props, options, warn) => {
    const r = readSizeNumber(props.r, 0.4);
    const teethRead = readNumber(props.teeth, 16, 4, 160);
    const depth = readSizeNumber(props.depth, 0.1);
    if (r.invalid) warn("radius (r)");
    if (teethRead.invalid) warn("teeth");
    if (depth.invalid) warn("depth");
    const teeth = Math.round(teethRead.value);
    const tooth = Math.min(readNumber(options.tooth, r.value * 0.15, r.value * 0.02, r.value * 0.48).value, r.value * 0.48);
    const rootR = r.value - tooth;
    const hole = Math.min(readNumber(options.hole, 0, 0, 1e3).value, rootR * 0.88);
    const defaultBevel = Math.min(0.012, depth.value * 0.18, tooth * 0.25);
    const bevel = Math.min(readNumber(options.bevel, defaultBevel, 0, 1e3).value, depth.value * 0.42, tooth * 0.4);
    return {
      key: `gear:${k(r.value)}:${teeth}:${k(depth.value)}:${k(tooth)}:${k(hole)}:${k(bevel)}`,
      make: () => {
        const shape = new THREE.Shape();
        const step2 = Math.PI * 2 / teeth;
        for (let i = 0; i < teeth; i++) {
          const a0 = i * step2;
          [
            [rootR, a0],
            [r.value, a0 + step2 * 0.16],
            [r.value, a0 + step2 * 0.46],
            [rootR, a0 + step2 * 0.62]
          ].forEach(([rad, ang], idx) => {
            const x = rad * Math.cos(ang);
            const y = rad * Math.sin(ang);
            if (i === 0 && idx === 0) shape.moveTo(x, y);
            else shape.lineTo(x, y);
          });
        }
        shape.closePath();
        if (hole > 1e-5) {
          const bore = new THREE.Path();
          bore.absarc(0, 0, hole, 0, Math.PI * 2, true);
          shape.holes.push(bore);
        }
        const g = new THREE.ExtrudeGeometry(shape, {
          depth: depth.value,
          bevelEnabled: bevel > 1e-5,
          bevelSize: bevel,
          bevelThickness: bevel,
          bevelSegments: 2,
          curveSegments: 8
        });
        g.translate(0, 0, -depth.value / 2);
        return g;
      },
      orient: (mesh) => orientFromZ(mesh, options.axis)
    };
  })
});
var helixOptionsSchema = partOptionsSchema.extend({
  /** Coil axis (default y, upright; "x" or "z" lays it along that axis). */
  axis: axisSchema.optional()
});
var helixProps = z2.object({
  r: z2.number().optional(),
  h: z2.number().optional(),
  coils: z2.number().optional(),
  wire: z2.number().optional(),
  ...partTail,
  options: helixOptionsSchema.optional()
});
var HelixCurve = class extends THREE.Curve {
  constructor(radius, height, turns) {
    super();
    this.radius = radius;
    this.height = height;
    this.turns = turns;
  }
  getPoint(t, target = new THREE.Vector3()) {
    const angle = t * this.turns * Math.PI * 2;
    return target.set(this.radius * Math.cos(angle), -this.height / 2 + this.height * t, this.radius * Math.sin(angle));
  }
};
var Helix = defineComponent2({
  name: "Helix",
  props: helixProps,
  description: "A helical coil of radius r, length h, `coils` turns and wire radius `wire` (options.axis turns it): springs, shock absorbers, electromagnetic coils, inductors, filaments, DNA strands.",
  component: partComponent("Helix", helixOptionsSchema, (props, options, warn) => {
    const r = readSizeNumber(props.r, 0.2);
    const h = readSizeNumber(props.h, 0.8);
    const coils = readNumber(props.coils, 6, 0.25, 80);
    const wire = readSizeNumber(props.wire, 0.025);
    if (r.invalid) warn("radius (r)");
    if (h.invalid) warn("height (h)");
    if (coils.invalid) warn("coils");
    if (wire.invalid) warn("wire");
    return {
      key: `helix:${k(r.value)}:${k(h.value)}:${k(coils.value)}:${k(wire.value)}`,
      make: () => {
        const tubularSegments = Math.min(1600, Math.max(24, Math.round(coils.value * 32)));
        return new THREE.TubeGeometry(new HelixCurve(r.value, h.value, coils.value), tubularSegments, wire.value, 12, false);
      },
      orient: (mesh) => orientToAxis(mesh, options.axis)
    };
  })
});
var ARROW_DEFAULT_MAT = "glow:#5E8DB5";
var arrowOptionsSchema = z2.object({
  /** Shaft radius (default 0.018). Scale it with the object: about 1% of its size. */
  r: z2.number().optional(),
  /** 0..1: see-through arrows for air, light or force over a part (default 1). */
  opacity: z2.number().optional(),
  /** Bend smoothly through the points instead of turning sharp corners (default false). */
  curve: z2.boolean().optional()
});
var arrowProps$1 = z2.object({
  points: z2.array(vec3Schema),
  mat: z2.string().optional(),
  options: arrowOptionsSchema.optional()
});
var nextArrowId = 0;
function arrowPoints(value) {
  if (!Array.isArray(value)) return [];
  const out = [];
  for (const p of value) {
    if (!Array.isArray(p) || p.length < 3) continue;
    if (!p.slice(0, 3).every((v2) => typeof v2 === "number" && Number.isFinite(v2))) continue;
    const v = new THREE.Vector3(p[0], p[1], p[2]);
    if (!out.length || out[out.length - 1].distanceToSquared(v) > 1e-12) out.push(v);
  }
  return out;
}
var UP = new THREE.Vector3(0, 1, 0);
var arrow$1 = {
  kind: "object3d",
  create(ctx) {
    const part = createPart("Arrow3D", new THREE.Mesh());
    const head = new THREE.Mesh();
    head.name = "arrowhead";
    head.userData.oui3TargetScale = new THREE.Vector3(1, 1, 1);
    part.root.add(head);
    const inst = {
      part,
      head,
      headKey: null,
      headHull: null,
      grow: ctx.inTemplate ? 1 : 0,
      stopGrow: () => {
      },
      id: nextArrowId++
    };
    if (ctx.inTemplate) return inst;
    inst.stopGrow = tween(ctx.loop, {
      from: 0,
      to: 1,
      ms: 400,
      onUpdate: (v) => {
        inst.grow = v;
        applyGrow(inst);
        ctx.loop.invalidate();
      }
    });
    return inst;
  },
  update(inst, props, ctx, prev) {
    const opts = arrowOptionsSchema.safeParse(props.options ?? {});
    const r = readNumber(opts.success ? opts.data.r : void 0, 0.018, 1e-3, 100).value;
    const opacity = opts.success ? opts.data.opacity : void 0;
    const smooth = opts.success && opts.data.curve === true;
    const points = arrowPoints(props.points);
    const { part, head } = inst;
    if (points.length < 2) {
      warnInvalid(ctx, "Arrow3D", "points (an arrow needs at least 2)");
      clearGeometry(part, ctx);
      head.visible = false;
    } else {
      const headLen = r * 8;
      const last = points[points.length - 1];
      const { path, dir } = smooth && points.length > 2 ? curvedShaft(points, headLen) : straightShaft(points, headLen);
      setGeometry(part, ctx, `arrow#${inst.id}:${k(r)}:${smooth ? "c" : "s"}:${points.map((p) => `${k(p.x)},${k(p.y)},${k(p.z)}`).join(";")}`, () => new THREE.TubeGeometry(path, Math.max(8, (points.length - 1) * 24), r, 12, false));
      const headKey = `arrowhead:${k(r)}`;
      if (inst.headKey !== headKey) {
        head.geometry = ctx.geometries.get(headKey, () => new THREE.ConeGeometry(r * 3, headLen, 20).translate(0, -headLen / 2, 0));
        if (inst.headKey) ctx.geometries.release(inst.headKey);
        inst.headKey = headKey;
      }
      head.position.copy(last);
      head.quaternion.setFromUnitVectors(UP, dir);
      head.visible = true;
    }
    const mat = typeof props.mat === "string" ? props.mat : ARROW_DEFAULT_MAT;
    const prevMat = typeof prev.mat === "string" ? prev.mat : prev.points ? ARROW_DEFAULT_MAT : void 0;
    part.root.userData.oui3NoEdges = true;
    applyPartCommon(part, { mat }, ctx, { mat: prevMat }, opacity === void 0 ? {} : { opacity });
    head.material = part.mesh.material;
    syncHeadOutline(inst, ctx);
    applyGrow(inst);
    ctx.figure?.boundsChanged();
    ctx.loop.invalidate();
  },
  dispose(inst, ctx) {
    inst.stopGrow();
    removeHeadOutline(inst, ctx);
    if (inst.headKey) ctx.geometries.release(inst.headKey);
    inst.headKey = null;
    disposePart(inst.part, ctx);
  },
  node: (inst) => inst.part.root
};
function straightShaft(points, headLen) {
  const last = points[points.length - 1];
  const before = points[points.length - 2];
  const dir = last.clone().sub(before).normalize();
  const segLen = last.distanceTo(before);
  const shaftEnd = last.clone().addScaledVector(dir, -Math.min(headLen * 0.8, segLen * 0.9));
  const shaft = [...points.slice(0, -1), shaftEnd];
  const path = new THREE.CurvePath();
  for (let i = 1; i < shaft.length; i++) path.add(new THREE.LineCurve3(shaft[i - 1], shaft[i]));
  return {
    path,
    dir
  };
}
function curvedShaft(points, headLen) {
  const curve = new THREE.CatmullRomCurve3(points, false, "centripetal");
  const length = Math.max(curve.getLength(), 1e-6);
  const end = Math.max(0.05, 1 - headLen * 0.8 / length);
  const samples = [];
  const n = Math.max(16, points.length * 16);
  for (let i = 0; i <= n; i++) samples.push(curve.getPointAt(i / n * end));
  const dir = curve.getTangentAt(1).normalize();
  return {
    path: new THREE.CatmullRomCurve3(samples, false, "centripetal"),
    dir
  };
}
function removeHeadOutline(inst, ctx) {
  if (!inst.headHull) return;
  const key = inst.headHull.userData.oui3GeometryKey;
  inst.headHull.removeFromParent();
  if (key) ctx.geometries.release(`outline:${key}`);
  inst.headHull = null;
}
function syncHeadOutline(inst, ctx) {
  const want = inst.head.visible && !!inst.headKey && inst.part.hull !== null;
  const hullKey = inst.headHull?.userData.oui3GeometryKey;
  if (inst.headHull && (!want || hullKey !== inst.headKey)) removeHeadOutline(inst, ctx);
  if (want && !inst.headHull && inst.headKey) inst.headHull = attachOutline(inst.head, inst.headKey, ctx);
}
function applyGrow(inst) {
  const geometry = inst.part.mesh?.geometry;
  if (geometry?.index) {
    const total = geometry.index.count;
    const n = inst.grow >= 1 ? total : Math.floor(total * inst.grow / 6) * 6;
    geometry.setDrawRange(0, n);
  }
  const done = inst.grow >= 1;
  inst.head.scale.setScalar(done ? 1 : 1e-3);
  if (inst.part.hull) inst.part.hull.visible = done && !inst.part.entering;
  if (inst.headHull) inst.headHull.visible = done && !inst.part.entering;
}
var Arrow3D = defineComponent2({
  name: "Arrow3D",
  props: arrowProps$1,
  description: 'A thick 3D arrow through points [[x,y,z], …], cone head on the last point: airflow, force, light, motion, data. Use solid "paint:#hex" for crisp ink-outlined arrows, or "glow:#hex" for light/heat. options: r (thickness), opacity, curve (smooth spline).',
  component: arrow$1
});
var labelOptionsSchema = z2.object({
  /** Which side the tag goes on (default auto: the side of the object the part is on). */
  side: z2.enum([
    "left",
    "right",
    "above",
    "below",
    "auto"
  ]).optional(),
  /** A pastel fill for the tag, to colour-code parts (default: plain paper). */
  tone: z2.enum([
    "sky",
    "mint",
    "peach",
    "lilac",
    "lemon"
  ]).optional()
});
var labelProps = z2.object({
  /** The part to point at (a statement name, e.g. `chip`). */
  target: z2.any(),
  text: z2.string(),
  options: labelOptionsSchema.optional()
});
var LABEL_GAP_EM = 1.9;
var LABEL_LAYOUT_SMOOTH = 0.24;
var FONT_PX = 15;
var SIDE_MARGIN_PX = 28;
var EDGE_PX = 6;
var TAG_GAP_PX = 10;
var labelsByFigure = /* @__PURE__ */ new WeakMap();
function idOf(target) {
  if (isElementNode(target)) return target.statementId ?? target.componentId;
  if (Array.isArray(target)) {
    for (const item of target.flat(Infinity)) {
      const id = idOf(item);
      if (id) return id;
    }
    return;
  }
  if (typeof target === "string") return target;
}
var label = {
  kind: "html",
  create(ctx) {
    const el = document.createElement("div");
    el.className = "oui3-label";
    el.hidden = true;
    const dot = document.createElement("span");
    dot.className = "oui3-label-dot";
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("class", "oui3-label-line");
    const line = document.createElementNS("http://www.w3.org/2000/svg", "line");
    svg.append(line);
    const tag = document.createElement("span");
    tag.className = "oui3-label-tag";
    el.append(svg, dot, tag);
    const inst = {
      el,
      dot,
      line,
      svg,
      tag,
      ctx,
      targetId: void 0,
      side: "auto",
      grow: 0,
      shown: false,
      text: "",
      typed: 0,
      unsubscribe: () => {
      },
      stopGrow: () => {
      },
      stopTyping: () => {
      },
      smoothAnchor: null,
      smoothAx: 0,
      smoothAy: 0,
      layoutTargetId: void 0
    };
    inst.unsubscribe = ctx.parts.subscribe(() => refresh(inst));
    if (ctx.figure) join(ctx.figure, inst);
    return inst;
  },
  update(inst, props) {
    const text = typeof props.text === "string" ? props.text : "";
    let same = 0;
    const limit = Math.min(inst.typed, text.length);
    while (same < limit && inst.text[same] === text[same]) same++;
    const typing = inst.shown && inst.typed < inst.text.length && same === inst.typed;
    inst.text = text;
    inst.typed = inst.ctx.view.isStreaming || typing ? same : text.length;
    inst.tag.textContent = text.slice(0, inst.typed);
    const nextTarget = idOf(props.target);
    if (nextTarget !== inst.targetId) resetLayoutSmooth(inst);
    inst.targetId = nextTarget;
    const options = labelOptionsSchema.safeParse(props.options ?? {});
    inst.side = options.success && options.data.side || "auto";
    inst.el.dataset.place = inst.side;
    const tone = options.success ? options.data.tone : void 0;
    if (tone) inst.tag.dataset.tone = tone;
    else delete inst.tag.dataset.tone;
    refresh(inst);
  },
  dispose(inst) {
    inst.unsubscribe();
    inst.stopGrow();
    inst.stopTyping();
    const figure2 = inst.ctx.figure;
    const group = figure2 && labelsByFigure.get(figure2);
    if (group) {
      group.labels.delete(inst);
      if (group.labels.size === 0) {
        group.stop();
        labelsByFigure.delete(figure2);
      }
    }
  },
  node: (inst) => inst.el
};
function join(figure2, inst) {
  let group = labelsByFigure.get(figure2);
  if (!group) {
    group = {
      labels: /* @__PURE__ */ new Set(),
      stop: figure2.onRender(() => layoutLabels(figure2))
    };
    labelsByFigure.set(figure2, group);
  }
  group.labels.add(inst);
}
function refresh(inst) {
  const show2 = !!(inst.targetId ? inst.ctx.parts.get(inst.targetId) : void 0) && !!inst.text && !!inst.ctx.figure;
  if (show2 && !inst.shown) {
    inst.shown = true;
    inst.grow = 0;
    inst.stopGrow();
    inst.stopGrow = tween(inst.ctx.loop, {
      from: 0,
      to: 1,
      ms: 250,
      onUpdate: (v) => inst.grow = v
    });
  } else if (!show2) {
    inst.shown = false;
    resetLayoutSmooth(inst);
  }
  inst.el.hidden = !show2;
  if (show2) typeOn(inst);
  if (inst.ctx.figure) layoutLabels(inst.ctx.figure);
  inst.ctx.loop.invalidate();
}
function typeOn(inst) {
  inst.stopTyping();
  inst.stopTyping = () => {
  };
  const from = inst.typed;
  const to = inst.text.length;
  if (from >= to) return;
  inst.stopTyping = tween(inst.ctx.loop, {
    from,
    to,
    ms: (to - from) * 22,
    ease: (t) => t,
    onUpdate: (v) => {
      const n = Math.floor(v);
      if (n === inst.typed) return;
      inst.typed = n;
      inst.tag.textContent = inst.text.slice(0, n);
    }
  });
}
function spinsWithTarget(target) {
  if (target.name === "spinner") return true;
  let spinning = false;
  target.traverse((o) => {
    if (o.name === "spinner") spinning = true;
  });
  if (spinning) return true;
  for (let o = target.parent; o; o = o.parent) if (o.name === "spinner") return true;
  return false;
}
function resetLayoutSmooth(inst) {
  inst.smoothAnchor = null;
  inst.layoutTargetId = void 0;
}
function smoothScalar(from, to, t) {
  return from + (to - from) * t;
}
function anchorOf(target, camera) {
  const box = measureParts(target, false);
  if (box.isEmpty()) {
    target.updateWorldMatrix(true, false);
    return target.getWorldPosition(new THREE.Vector3());
  }
  const centre2 = box.getCenter(new THREE.Vector3());
  if (spinsWithTarget(target)) return centre2;
  const camPos = camera.getWorldPosition(new THREE.Vector3());
  let best = centre2;
  let bestDist = Infinity;
  for (const axis of [
    "x",
    "y",
    "z"
  ]) for (const end of [box.min[axis], box.max[axis]]) {
    const face = centre2.clone();
    face[axis] = end;
    const d = face.distanceToSquared(camPos);
    if (d < bestDist) {
      bestDist = d;
      best = face;
    }
  }
  return best;
}
function smoothLayoutPoint(inst, anchor, screenX, screenY) {
  const t = prefersReducedMotion() ? 1 : LABEL_LAYOUT_SMOOTH;
  if (inst.layoutTargetId !== inst.targetId || !inst.smoothAnchor) {
    inst.layoutTargetId = inst.targetId;
    inst.smoothAnchor = anchor.clone();
    inst.smoothAx = screenX;
    inst.smoothAy = screenY;
    return {
      anchor: inst.smoothAnchor,
      ax: screenX,
      ay: screenY
    };
  }
  inst.smoothAnchor.lerp(anchor, t);
  inst.smoothAx = smoothScalar(inst.smoothAx, screenX, t);
  inst.smoothAy = smoothScalar(inst.smoothAy, screenY, t);
  return {
    anchor: inst.smoothAnchor,
    ax: inst.smoothAx,
    ay: inst.smoothAy
  };
}
function toScreen(p, camera, w, h) {
  const n = p.clone().project(camera);
  return {
    x: (n.x * 0.5 + 0.5) * w,
    y: (-n.y * 0.5 + 0.5) * h
  };
}
function layoutLabels(figure2) {
  const group = labelsByFigure.get(figure2);
  if (!group) return;
  const size = figure2.size();
  const w = size.width || 400;
  const h = size.height || 300;
  const camera = figure2.camera;
  camera.updateMatrixWorld();
  const bounds = figure2.bounds().clone();
  figure2.root.updateMatrixWorld(true);
  let minX = w / 2;
  let maxX = w / 2;
  let minY = h / 2;
  let maxY = h / 2;
  if (!bounds.isEmpty()) {
    const box = bounds.applyMatrix4(figure2.root.matrixWorld);
    minX = Infinity;
    maxX = -Infinity;
    minY = Infinity;
    maxY = -Infinity;
    for (const x of [box.min.x, box.max.x]) for (const y of [box.min.y, box.max.y]) for (const z3 of [box.min.z, box.max.z]) {
      const s = toScreen(new THREE.Vector3(x, y, z3), camera, w, h);
      minX = Math.min(minX, s.x);
      maxX = Math.max(maxX, s.x);
      minY = Math.min(minY, s.y);
      maxY = Math.max(maxY, s.y);
    }
  }
  const sides = {
    left: [],
    right: [],
    above: [],
    below: []
  };
  for (const inst of group.labels) {
    if (!inst.shown || !inst.targetId) continue;
    const target = inst.ctx.parts.get(inst.targetId);
    const obj = figure2.css2d.objectFor(inst.el);
    if (!target || !obj) continue;
    const seen = isShown(target);
    inst.el.hidden = !seen;
    if (!seen) continue;
    const rawAnchor = anchorOf(target, camera);
    if (!rawAnchor) continue;
    const rawScreen = toScreen(rawAnchor, camera, w, h);
    const { anchor, ax, ay } = smoothLayoutPoint(inst, rawAnchor, rawScreen.x, rawScreen.y);
    obj.parent?.updateWorldMatrix(true, false);
    obj.position.copy(obj.parent ? obj.parent.worldToLocal(anchor.clone()) : anchor);
    const side = inst.side === "auto" ? figure2.sideOf(anchor) : inst.side;
    sides[side].push({
      inst,
      obj,
      ax,
      ay,
      y: ay
    });
    if (side === "above" || side === "below") sides[side].at(-1).y = ax;
  }
  const gap = LABEL_GAP_EM * FONT_PX;
  for (const side of ["left", "right"]) {
    const list = sides[side].sort((a, b) => a.ay - b.ay);
    spreadAround(list, gap);
    const overflow = list.length ? list[list.length - 1].y - (h - EDGE_PX) : 0;
    if (overflow > 0) for (const p of list) p.y = Math.max(EDGE_PX, p.y - overflow);
    const tagX = side === "left" ? Math.max(EDGE_PX, minX - SIDE_MARGIN_PX) : Math.min(w - EDGE_PX, maxX + SIDE_MARGIN_PX);
    untangle(list, tagX);
    for (const p of list) draw(p.inst, side, tagX - p.ax, p.y - p.ay, p.y);
  }
  for (const side of ["above", "below"]) {
    const list = sides[side].sort((a, b) => a.ax - b.ax);
    const widths = list.map((p) => tagWidth(p.inst));
    for (let i = 1; i < list.length; i++) {
      const need = (widths[i - 1] + widths[i]) / 2 + TAG_GAP_PX;
      list[i].y = Math.max(list[i].y, list[i - 1].y + need);
    }
    if (list.length) {
      const right = list.at(-1).y + widths.at(-1) / 2 - (w - EDGE_PX);
      if (right > 0) for (const p of list) p.y -= right;
      const left = EDGE_PX - (list[0].y - widths[0] / 2);
      if (left > 0) for (const p of list) p.y += left;
    }
    const tagY = side === "above" ? Math.max(EDGE_PX + FONT_PX, minY - SIDE_MARGIN_PX) : Math.min(h - EDGE_PX - FONT_PX, maxY + SIDE_MARGIN_PX);
    for (const p of list) draw(p.inst, side, p.y - p.ax, tagY - p.ay, tagY);
  }
}
function spreadAround(list, gap) {
  const groups = [];
  const centredTop = (g) => g.anchorSum / g.count - (g.count - 1) * gap / 2;
  for (let i = 0; i < list.length; i++) {
    let g = {
      first: i,
      count: 1,
      anchorSum: list[i].ay,
      top: list[i].ay
    };
    while (groups.length) {
      const prev = groups[groups.length - 1];
      const prevBottom = prev.top + (prev.count - 1) * gap;
      if (g.top >= prevBottom + gap) break;
      groups.pop();
      g = {
        first: prev.first,
        count: prev.count + g.count,
        anchorSum: prev.anchorSum + g.anchorSum,
        top: 0
      };
      g.top = centredTop(g);
    }
    groups.push(g);
  }
  for (const g of groups) for (let k2 = 0; k2 < g.count; k2++) list[g.first + k2].y = g.top + k2 * gap;
}
function untangle(list, tagX) {
  for (let pass = 0; pass < list.length; pass++) {
    let swapped = false;
    for (let i = 0; i + 1 < list.length; i++) {
      const a = list[i];
      const b = list[i + 1];
      if (segmentsCross(tagX, a.y, a.ax, a.ay, tagX, b.y, b.ax, b.ay)) {
        [a.y, b.y] = [b.y, a.y];
        list[i] = b;
        list[i + 1] = a;
        swapped = true;
      }
    }
    if (!swapped) return;
  }
}
function segmentsCross(x1, y1, x2, y2, x3, y3, x4, y4) {
  const side = (ax, ay, bx, by, px, py) => Math.sign((bx - ax) * (py - ay) - (by - ay) * (px - ax));
  return side(x1, y1, x2, y2, x3, y3) * side(x1, y1, x2, y2, x4, y4) < 0 && side(x3, y3, x4, y4, x1, y1) * side(x3, y3, x4, y4, x2, y2) < 0;
}
function isShown(obj) {
  for (let o = obj; o; o = o.parent) if (!o.visible) return false;
  return true;
}
function tagWidth(inst) {
  return inst.tag.offsetWidth || (inst.tag.textContent?.length ?? 0) * FONT_PX * 0.5 + 12;
}
function draw(inst, side, dx, dy, screenY) {
  const g = inst.grow;
  inst.el.dataset.side = side;
  inst.el.dataset.screenY = screenY.toFixed(1);
  inst.line.setAttribute("x1", "0");
  inst.line.setAttribute("y1", "0");
  inst.line.setAttribute("x2", (dx * g).toFixed(1));
  inst.line.setAttribute("y2", (dy * g).toFixed(1));
  inst.tag.style.left = `${dx}px`;
  inst.tag.style.top = `${dy}px`;
  inst.tag.style.transform = side === "left" ? "translate(-100%, -50%)" : side === "right" ? "translate(0, -50%)" : side === "above" ? "translate(-50%, -100%)" : "translate(-50%, 0)";
  inst.tag.style.opacity = String(g);
}
var Label = defineComponent2({
  name: "Label",
  props: labelProps,
  description: 'A callout with a leader line from a part to its name: Label(part, "name"). Label the 3–5 parts that matter. options: side ("left" | "right" | "above" | "below"; above/below suit long objects) and tone (a pastel tag colour to colour-code related parts).',
  component: label
});
var LABEL_PACE = {
  cps: 60,
  catchUpMs: 220
};
function typeStep(shown, target, dtMs, pace) {
  const remaining = target - shown;
  if (remaining <= 0) return target;
  const dt = Math.max(0, dtMs);
  const steady = pace.cps * dt / 1e3;
  const catchUp = remaining * Math.min(1, dt / Math.max(1, pace.catchUpMs));
  return Math.min(target, shown + Math.max(steady, catchUp));
}
function sharedPrefix(a, b) {
  const n = Math.min(a.length, b.length);
  let i = 0;
  while (i < n && a.charCodeAt(i) === b.charCodeAt(i)) i++;
  return i;
}
function createTypewriter(loop, write, pace = LABEL_PACE) {
  let target = "";
  let shown = "";
  let pos = 0;
  let stopAnim = null;
  const show2 = (next) => {
    if (next === shown) return;
    shown = next;
    write(shown);
  };
  function finish() {
    stopAnim?.();
    stopAnim = null;
    pos = target.length;
    show2(target);
  }
  return {
    get target() {
      return target;
    },
    set(text, animate) {
      target = text;
      if (!animate && !stopAnim || prefersReducedMotion()) return finish();
      pos = Math.min(pos, sharedPrefix(shown, target));
      show2(target.slice(0, Math.floor(pos)));
      if (pos >= target.length) return finish();
      if (stopAnim) return;
      stopAnim = loop.animate((dt) => {
        pos = typeStep(pos, target.length, dt, pace);
        show2(target.slice(0, Math.floor(pos)));
        if (pos < target.length) return true;
        stopAnim = null;
        return false;
      });
    },
    finish,
    stop() {
      stopAnim?.();
      stopAnim = null;
    }
  };
}
var SHADOW_OPACITY = 0.32;
var TEXTURE_SIZE = 64;
var gradient = null;
function gradientTexture() {
  if (gradient) return gradient;
  const n = TEXTURE_SIZE;
  const data = new Uint8Array(n * n * 4);
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const dx = (x + 0.5) / n - 0.5;
    const dy = (y + 0.5) / n - 0.5;
    const d = Math.min(1, Math.hypot(dx, dy) * 2);
    const a = Math.pow(1 - d, 1.8);
    data.set([
      0,
      0,
      0,
      Math.round(a * 255)
    ], (y * n + x) * 4);
  }
  gradient = new THREE.DataTexture(data, n, n, THREE.RGBAFormat);
  gradient.magFilter = THREE.LinearFilter;
  gradient.minFilter = THREE.LinearFilter;
  gradient.needsUpdate = true;
  return gradient;
}
function createContactShadow() {
  const material = new THREE.MeshBasicMaterial({
    map: gradientTexture(),
    transparent: true,
    opacity: SHADOW_OPACITY,
    depthWrite: false,
    toneMapped: false
  });
  const geometry = new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2);
  const mesh = new THREE.Mesh(geometry, material);
  mesh.name = "contact-shadow";
  mesh.raycast = () => {
  };
  mesh.userData.oui3NoBounds = true;
  mesh.renderOrder = -1;
  mesh.visible = false;
  return {
    mesh,
    fit(box, spinning) {
      if (box.isEmpty()) {
        mesh.visible = false;
        return;
      }
      const size = box.getSize(new THREE.Vector3());
      const centre2 = box.getCenter(new THREE.Vector3());
      let w = size.x;
      let d = size.z;
      if (spinning) {
        let r = 0;
        for (const x of [box.min.x, box.max.x]) for (const z3 of [box.min.z, box.max.z]) r = Math.max(r, Math.hypot(x, z3));
        w = d = 2 * r;
        centre2.x = centre2.z = 0;
      }
      const floor = Math.max(w, d, size.y * 0.5) * 0.35;
      mesh.scale.set(Math.max(w * 1.25, floor), 1, Math.max(d * 1.25, floor));
      mesh.position.set(centre2.x, box.min.y - size.y * 2e-3, centre2.z);
      mesh.visible = true;
    },
    dispose() {
      geometry.dispose();
      material.dispose();
    }
  };
}
var figureOptionsSchema = z2.object({
  /** Degrees the camera looks down from (about x). */
  tilt: z2.number().optional(),
  /** Turntable speed in revolutions per 10 s. */
  spin: z2.number().optional(),
  /** Viewport height in CSS px (default 360). */
  height: z2.number().optional(),
  /** A CSS colour painted behind the parts (default: transparent). */
  background: z2.string().optional(),
  /** The ink outline on parts (default true). */
  outline: z2.boolean().optional(),
  /** A soft contact shadow under the object (default true). */
  shadow: z2.boolean().optional()
});
var figureProps = z2.object({
  title: z2.string().optional(),
  children: z2.array(z2.any()),
  options: figureOptionsSchema.optional()
});
var DEFAULT_HEIGHT = 360;
var DEFAULT_TILT = 18;
var FRAME_MS = 400;
function inkColour(el) {
  return getComputedStyle(el).getPropertyValue("--oui3-ink").trim() || "#2b2a28";
}
var figure = {
  kind: "html",
  create(ctx) {
    const el = document.createElement("figure");
    el.className = "oui3-figure";
    const titleEl = document.createElement("figcaption");
    titleEl.className = "oui3-figure-title oui3-grid-paper";
    const viewport = document.createElement("div");
    viewport.className = "oui3-figure-viewport oui3-interactive";
    viewport.style.height = `${DEFAULT_HEIGHT}px`;
    el.append(titleEl, viewport);
    const scene = new THREE.Scene();
    const root = new THREE.Group();
    root.name = "figure-root";
    scene.add(root);
    const key = new THREE.DirectionalLight(16777215, 1.6);
    key.position.set(3, 5, 4);
    const fill = new THREE.DirectionalLight(14674175, 0.5);
    fill.position.set(-4, 2, -3);
    const hemi = new THREE.HemisphereLight(16777215, 14208959, 0.35);
    scene.add(key, fill, hemi);
    const contactShadow = createContactShadow();
    scene.add(contactShadow.mesh);
    const shared2 = acquireSharedRenderer();
    scene.environment = shared2.environment();
    scene.environmentIntensity = 0.9;
    const camera = new THREE.PerspectiveCamera(35, 1, 0.01, 2e3);
    const tilt = THREE.MathUtils.degToRad(DEFAULT_TILT);
    camera.position.set(0, Math.sin(tilt) * 4, Math.cos(tilt) * 4);
    camera.lookAt(0, 0, 0);
    const css2d = new CSS2DRenderer();
    Object.assign(css2d.domElement.style, {
      position: "absolute",
      inset: "0",
      pointerEvents: "none",
      zIndex: "calc(var(--oui3-canvas-z, 10) + 1)"
    });
    css2d.domElement.className = "oui3-figure-labels";
    viewport.append(css2d.domElement);
    const floating = /* @__PURE__ */ new Set();
    const renderHooks = /* @__PURE__ */ new Set();
    let bounds = new THREE.Box3();
    const viewportSize = {
      width: 0,
      height: 0
    };
    const outlineMaterial = createOutlineMaterial(inkColour(viewport));
    const controls = new OrbitControls(camera, viewport);
    controls.enableDamping = false;
    controls.enabled = !ctx.view.isStreaming;
    const inst = {};
    let reframeQueued = false;
    const handle = {
      scene,
      camera,
      root,
      element: viewport,
      outline: {
        enabled: true,
        material: outlineMaterial
      },
      css2d: {
        add: (obj) => {
          floating.add(obj);
          handle.boundsChanged();
        },
        remove: (obj) => {
          floating.delete(obj);
          handle.boundsChanged();
        },
        objectFor: (el2) => [...floating].find((obj) => obj.element === el2)
      },
      boundsChanged() {
        if (reframeQueued) return;
        reframeQueued = true;
        queueMicrotask(() => {
          reframeQueued = false;
          if (!inst.disposed) reframe(inst, ctx);
        });
      },
      sideOf(point) {
        const centre2 = bounds.isEmpty() ? new THREE.Vector3() : bounds.getCenter(new THREE.Vector3());
        root.localToWorld(centre2);
        const a = point.clone().project(camera);
        const b = centre2.project(camera);
        return a.x < b.x ? "left" : "right";
      },
      controls,
      bounds: () => bounds,
      size: () => viewportSize,
      onRender(fn) {
        renderHooks.add(fn);
        return () => void renderHooks.delete(fn);
      }
    };
    Object.assign(inst, {
      el,
      titleEl,
      titleTyper: createTypewriter(ctx.loop, (text) => titleEl.textContent = text),
      viewport,
      handle,
      shared: shared2,
      controls,
      css2d,
      userMoved: false,
      framed: false,
      disposed: false,
      cancelCameraTween: () => {
      },
      shadow: contactShadow,
      stopSpin: () => {
      },
      spin: 0
    });
    inst.setBounds = (b) => void (bounds = b);
    inst.labelEdges = () => {
      let left = false;
      let right = false;
      let above = false;
      let below = false;
      for (const obj of floating) {
        if (!obj.element.classList.contains("oui3-label")) continue;
        const place = obj.element.dataset.place;
        if (place === "above") above = true;
        else if (place === "below") below = true;
        else if (place === "left") left = true;
        else if (place === "right") right = true;
        else {
          left = true;
          right = true;
        }
      }
      return {
        left,
        right,
        above,
        below
      };
    };
    const resize = (width, height) => {
      if (!(width > 0) || !(height > 0)) return;
      const aspect = width / height;
      if (camera.aspect !== aspect) {
        camera.aspect = aspect;
        camera.updateProjectionMatrix();
      }
      viewportSize.width = width;
      viewportSize.height = height;
      css2d.setSize(width, height);
    };
    inst.resize = resize;
    let observer;
    if (typeof ResizeObserver !== "undefined") {
      observer = new ResizeObserver((entries) => {
        for (const entry of entries) resize(entry.contentRect.width, entry.contentRect.height);
        handle.boundsChanged();
        shared2.requestFrame();
      });
      observer.observe(viewport);
    }
    controls.addEventListener("start", () => {
      inst.userMoved = true;
      inst.cancelCameraTween();
    });
    controls.addEventListener("change", () => shared2.requestFrame());
    inst.unregister = shared2.register({
      element: viewport,
      scene,
      camera,
      visible: true,
      beforeRender(rect) {
        resize(rect.width, rect.height);
        for (const fn of [...renderHooks]) fn();
        css2d.render(scene, camera);
      }
    });
    inst.disposeExtras = () => {
      contactShadow.dispose();
      observer?.disconnect();
      outlineMaterial.dispose();
      css2d.domElement.remove();
      floating.clear();
      renderHooks.clear();
    };
    return inst;
  },
  update(inst, props, ctx, prev) {
    const options = figureOptionsSchema.catch({}).parse(props.options ?? {});
    const prevOptions = figureOptionsSchema.catch({}).parse(prev.options ?? {});
    inst.titleTyper.set(props.title ?? "", ctx.view.isStreaming);
    inst.titleEl.hidden = !props.title;
    const height = clampHeight(options.height);
    inst.viewport.style.height = `${height}px`;
    inst.handle.scene.background = options.background ? new THREE.Color(safeColour(options.background)) : null;
    inst.shadow.mesh.material.visible = options.shadow !== false;
    const outline = options.outline !== false;
    if (outline !== inst.handle.outline.enabled) {
      inst.handle.outline.enabled = outline;
      const partCtx = {
        ...ctx,
        figure: inst.handle
      };
      inst.handle.root.traverse((obj) => {
        const part = obj.userData.oui3Part;
        if (part) syncOutline(part, partCtx);
      });
      ctx.loop.invalidate();
    }
    inst.controls.enabled = !ctx.view.isStreaming;
    if (options.tilt !== prevOptions.tilt && !inst.userMoved) {
      const tilt = THREE.MathUtils.degToRad(clamp(options.tilt ?? DEFAULT_TILT, -89, 89));
      const target = inst.controls.target;
      const distance = Math.max(inst.handle.camera.position.distanceTo(target), 1e-3);
      inst.handle.camera.position.set(target.x + Math.sin(0.5) * Math.cos(tilt) * distance, target.y + Math.sin(tilt) * distance, target.z + Math.cos(0.5) * Math.cos(tilt) * distance);
      inst.handle.boundsChanged();
    }
    const spin = Number.isFinite(options.spin) ? clamp(options.spin, -20, 20) : 0;
    if (spin !== inst.spin) {
      inst.spin = spin;
      inst.handle.boundsChanged();
      inst.stopSpin();
      inst.stopSpin = () => {
      };
      if (spin !== 0 && !prefersReducedMotion()) inst.stopSpin = ctx.loop.animate((dt) => {
        inst.handle.root.rotation.y += Math.PI * 2 * inst.spin / 1e4 * dt;
        return true;
      });
    }
    inst.handle.boundsChanged();
    ctx.loop.invalidate();
  },
  dispose(inst) {
    inst.disposed = true;
    inst.titleTyper.stop();
    inst.stopSpin();
    inst.cancelCameraTween();
    inst.unregister();
    inst.controls.dispose();
    inst.disposeExtras();
    inst.shared.release();
  },
  node: (inst) => inst.el,
  childHost: (inst) => ({
    layer: "object3d",
    parent: inst.handle.root
  }),
  childContext: (inst) => ({ figure: inst.handle })
};
function reframe(inst, ctx) {
  const { handle } = inst;
  const box = measureParts(handle.root);
  inst.setBounds(box);
  if (box.isEmpty()) {
    inst.shadow.fit(box, false);
    return;
  }
  const radius = box.getBoundingSphere(new THREE.Sphere()).radius;
  inst.shadow.fit(box, inst.spin !== 0);
  setOutlineWidth(handle.outline.material, radius);
  ctx.loop.invalidate();
  if (inst.userMoved) return;
  const camera = handle.camera;
  const { width, height } = handle.size();
  const edges = inst.labelEdges();
  const sideStrip = width > 0 ? Math.min(LABEL_ROOM_PX, width * 0.16) : 0;
  const rowStrip = height > 0 ? Math.min(LABEL_ROW_PX, height * 0.1) : 0;
  const usableW = width > 0 ? Math.max(1, width - (edges.left ? sideStrip : 0) - (edges.right ? sideStrip : 0)) : 1;
  const usableH = height > 0 ? Math.max(1, height - (edges.above ? rowStrip : 0) - (edges.below ? rowStrip : 0)) : 1;
  const aspect = width > 0 && height > 0 ? usableW / usableH : camera.aspect;
  const margin = height > 0 ? FRAME_MARGIN * (height / usableH) : FRAME_MARGIN;
  const spinning = inst.spin !== 0;
  const points = spinning ? void 0 : measurePartCorners(handle.root);
  const { position, target } = fitCamera(camera, box, aspect, margin, inst.controls.target, {
    spinning,
    points
  });
  camera.near = Math.max(radius / 1e3, 1e-4);
  camera.far = Math.max(radius * 100, 10);
  camera.updateProjectionMatrix();
  inst.cancelCameraTween();
  if (!inst.framed) {
    inst.framed = true;
    camera.position.copy(position);
    inst.controls.target.copy(target);
    camera.lookAt(target);
    return;
  }
  const fromPos = camera.position.clone();
  const fromTarget = inst.controls.target.clone();
  inst.cancelCameraTween = tween(ctx.loop, {
    from: 0,
    to: 1,
    ms: FRAME_MS,
    onUpdate(t) {
      camera.position.lerpVectors(fromPos, position, t);
      inst.controls.target.lerpVectors(fromTarget, target, t);
      camera.lookAt(inst.controls.target);
    }
  });
}
var FRAME_MARGIN = 1.05;
var LABEL_ROOM_PX = 110;
var LABEL_ROW_PX = 34;
function clamp(v, lo, hi) {
  return Math.min(hi, Math.max(lo, v));
}
function clampHeight(h) {
  return Number.isFinite(h) ? clamp(h, 80, 2e3) : DEFAULT_HEIGHT;
}
function safeColour(css2) {
  const c = new THREE.Color();
  try {
    c.setStyle(css2);
    return css2;
  } catch {
    return "#fbf8f1";
  }
}
var Figure$1 = defineComponent2({
  name: "Figure",
  props: figureProps,
  description: "A 3D viewport: put 3D parts (Box, Cyl, Group, …) and their Labels in children. Use it for any physical object or 3D process.",
  component: figure
});
var groupOptionsSchema = partOptionsSchema.extend({
  /** Revolutions per 10 s (a running fan: 5–20). */
  spin: z2.number().optional(),
  /** The spin axis (default y). */
  spinAxis: z2.enum([
    "x",
    "y",
    "z"
  ]).optional(),
  /** 0..1: pull the children outward from the centre (read it from a $state for a slider). */
  explode: z2.number().optional()
});
var Group$1 = defineComponent2({
  name: "Group",
  props: z2.object({
    children: z2.array(z2.any()),
    at: partTail.at,
    options: groupOptionsSchema.optional(),
    onClick: partTail.onClick
  }),
  description: "Groups parts so they move, rotate, spin (options.spin) or explode apart (options.explode 0..1) together.",
  component: {
    kind: "object3d",
    create(ctx) {
      const part = createPart("Group", null);
      const spinner = new THREE.Group();
      spinner.name = "spinner";
      part.root.add(spinner);
      enterAnimation(part, ctx);
      return {
        part,
        spinner,
        stopSpin: () => {
        },
        spinKey: "",
        explode: 0,
        explodeQueued: false,
        disposed: false
      };
    },
    update(inst, props, ctx, prev) {
      const opts = readOptions(groupOptionsSchema, props.options);
      if (opts.invalid) warnInvalid(ctx, "Group", "options");
      applyPartCommon(inst.part, props, ctx, prev, opts.value);
      const spin = readNumber(opts.value.spin, 0, -60, 60).value;
      const axis = opts.value.spinAxis ?? "y";
      const spinKey = `${spin}:${axis}`;
      if (spinKey !== inst.spinKey) {
        inst.spinKey = spinKey;
        inst.stopSpin();
        inst.spinner.rotation.set(0, 0, 0);
        inst.stopSpin = applySpin(inst.spinner, spin, axis, ctx.loop);
      }
      inst.explode = readNumber(opts.value.explode, 0, 0, 1).value;
      if (!inst.explodeQueued) {
        inst.explodeQueued = true;
        queueMicrotask(() => {
          inst.explodeQueued = false;
          if (inst.disposed) return;
          applyExplode(inst.spinner, inst.explode);
          ctx.figure?.boundsChanged();
          ctx.loop.invalidate();
        });
      }
      ctx.loop.invalidate();
    },
    dispose(inst, ctx) {
      inst.disposed = true;
      inst.stopSpin();
      disposePart(inst.part, ctx);
    },
    node: (inst) => inst.part.root,
    childHost: (inst) => ({
      layer: "object3d",
      parent: inst.spinner
    })
  }
});
var flowOptionsSchema = z2.object({
  /** Units per second along the path (default 0.6). */
  speed: z2.number().optional(),
  /** How many particles (default 24). */
  count: z2.number().optional(),
  /** Particle size in scene units (default 0.03). */
  size: z2.number().optional()
});
var flowProps = z2.object({
  path: z2.array(vec3Schema),
  color: z2.string().optional(),
  options: flowOptionsSchema.optional()
});
var FLOW_DEFAULT_COLOR = "#7FB7E6";
var MAX_COUNT = 2e3;
var FlowSystem = class {
  geometry = new THREE.BufferGeometry();
  curve = null;
  length = 0;
  /** How far along the path (in units) the first particle is. */
  travelled = 0;
  speed = 0.6;
  count = 0;
  set(path, speed, count) {
    this.speed = speed;
    if (path.length < 2) {
      this.curve = null;
      this.length = 0;
    } else {
      const curve = new THREE.CurvePath();
      for (let i = 1; i < path.length; i++) curve.add(new THREE.LineCurve3(path[i - 1], path[i]));
      this.curve = curve;
      this.length = curve.getLength();
      this.geometry.boundingBox = new THREE.Box3().setFromPoints(path);
      this.geometry.boundingSphere = this.geometry.boundingBox.getBoundingSphere(new THREE.Sphere());
    }
    const n = this.curve ? count : 0;
    if (n !== this.count || !this.geometry.getAttribute("position")) {
      this.count = n;
      this.geometry.setAttribute("position", new THREE.BufferAttribute(new Float32Array(Math.max(n, 1) * 3), 3));
      this.geometry.setDrawRange(0, n);
    }
    this.place();
  }
  /** Advance by `dtMs` milliseconds. */
  step(dtMs) {
    if (!this.curve || this.length <= 0) return;
    this.travelled = (this.travelled + this.speed * dtMs / 1e3) % this.length;
    if (this.travelled < 0) this.travelled += this.length;
    this.place();
  }
  /** Arc-length position (0..length) of particle `i`. */
  distanceOf(i) {
    if (this.length <= 0) return 0;
    return (this.travelled + i / this.count * this.length) % this.length;
  }
  place() {
    const attr = this.geometry.getAttribute("position");
    if (!this.curve || !attr) return;
    const p = new THREE.Vector3();
    for (let i = 0; i < this.count; i++) {
      this.curve.getPointAt(this.distanceOf(i) / this.length, p);
      attr.setXYZ(i, p.x, p.y, p.z);
    }
    attr.needsUpdate = true;
  }
};
function isColor(value) {
  return /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.test(value) || value.toLowerCase() in THREE.Color.NAMES;
}
var Flow = defineComponent2({
  name: "Flow",
  props: flowProps,
  description: "Particles streaming along a path of 3D points: airflow, liquid, data packets. options {speed, count, size}.",
  component: {
    kind: "object3d",
    create() {
      const system = new FlowSystem();
      const material = new THREE.PointsMaterial({
        color: FLOW_DEFAULT_COLOR,
        size: 0.03,
        sizeAttenuation: true,
        transparent: true,
        depthWrite: false
      });
      const points = new THREE.Points(system.geometry, material);
      points.name = "Flow";
      return {
        system,
        points,
        material,
        stop: null
      };
    },
    update(inst, props, ctx) {
      const opts = flowOptionsSchema.safeParse(props.options ?? {});
      const o = opts.success ? opts.data : {};
      if (!opts.success) warnInvalid(ctx, "Flow", "options");
      const speed = readNumber(o.speed, 0.6, -100, 100).value;
      const count = Math.round(readNumber(o.count, 24, 1, MAX_COUNT).value);
      const size = readNumber(o.size, 0.03, 1e-3, 10).value;
      const path = arrowPoints(props.path);
      if (path.length < 2) warnInvalid(ctx, "Flow", "path (a flow needs at least 2 points)");
      inst.system.set(path, speed, count);
      inst.material.size = size;
      const color = typeof props.color === "string" ? props.color : FLOW_DEFAULT_COLOR;
      if (isColor(color)) inst.material.color.set(color);
      else if (!ctx.view.isStreaming) {
        warnInvalid(ctx, "Flow", "color");
        inst.material.color.set(FLOW_DEFAULT_COLOR);
      }
      const moving = inst.system.count > 0 && speed !== 0 && !prefersReducedMotion();
      if (moving && !inst.stop) inst.stop = ctx.loop.animate((dt) => {
        inst.system.step(dt);
        return true;
      });
      else if (!moving && inst.stop) {
        inst.stop();
        inst.stop = null;
      }
      ctx.figure?.boundsChanged();
      ctx.loop.invalidate();
    },
    dispose(inst) {
      inst.stop?.();
      inst.stop = null;
      inst.system.geometry.dispose();
      inst.material.dispose();
    },
    node: (inst) => inst.points
  }
});
function hashSeed(seed) {
  let h = 2166136261;
  for (let i = 0; i < seed.length; i++) {
    h ^= seed.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}
function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a = a + 1831565813 >>> 0;
    let t = a;
    t = Math.imul(t ^ t >>> 15, t | 1);
    t ^= t + Math.imul(t ^ t >>> 7, t | 61);
    return ((t ^ t >>> 14) >>> 0) / 4294967296;
  };
}
var f = (n) => String(+n.toFixed(2));
var FULL_BEND_LENGTH = 24;
function wobble(path, seed, amplitude = 1.2) {
  const pts = path.filter((p) => Number.isFinite(p[0]) && Number.isFinite(p[1]));
  if (pts.length === 0) return "";
  const [x0, y0] = pts[0];
  let d = `M ${f(x0)} ${f(y0)}`;
  const rand = mulberry32(hashSeed(seed));
  for (let i = 1; i < pts.length; i++) {
    const [ax, ay] = pts[i - 1];
    const [bx, by] = pts[i];
    if (!(amplitude > 0)) {
      d += ` L ${f(bx)} ${f(by)}`;
      continue;
    }
    const dx = bx - ax;
    const dy = by - ay;
    const len = Math.hypot(dx, dy);
    const r = rand() * 2 - 1;
    if (len === 0) {
      d += ` L ${f(bx)} ${f(by)}`;
      continue;
    }
    const nx = -dy / len;
    const ny = dx / len;
    const bend = r * amplitude * Math.min(1, len / FULL_BEND_LENGTH);
    const cx = (ax + bx) / 2 + nx * bend;
    const cy = (ay + by) / 2 + ny * bend;
    d += ` Q ${f(cx)} ${f(cy)} ${f(bx)} ${f(by)}`;
  }
  return d;
}
function roundedRectPoints(x, y, w, h, r) {
  const rr = Math.max(0, Math.min(r, w / 2, h / 2));
  const steps2 = 3;
  const pts = [];
  const corners2 = [
    [
      x + w - rr,
      y + rr,
      -Math.PI / 2
    ],
    [
      x + w - rr,
      y + h - rr,
      0
    ],
    [
      x + rr,
      y + h - rr,
      Math.PI / 2
    ],
    [
      x + rr,
      y + rr,
      Math.PI
    ]
  ];
  for (const [cx, cy, start] of corners2) for (let s = 0; s <= steps2; s++) {
    const a = start + s / steps2 * (Math.PI / 2);
    pts.push([cx + rr * Math.cos(a), cy + rr * Math.sin(a)]);
  }
  pts.push([...pts[0]]);
  return pts;
}
var SVG_NS$1 = "http://www.w3.org/2000/svg";
var TONES = [
  "sky",
  "mint",
  "peach",
  "lilac",
  "lemon",
  "ink"
];
var toneSchema = z2.enum(TONES);
function readPoint(value) {
  if (value === void 0 || value === null) return {
    value: null,
    invalid: false
  };
  if (!Array.isArray(value) || value.length < 2 || typeof value[0] !== "number" || typeof value[1] !== "number" || !Number.isFinite(value[0]) || !Number.isFinite(value[1])) return {
    value: null,
    invalid: true
  };
  return {
    value: [value[0], value[1]],
    invalid: false
  };
}
function readTone(ctx, component, value, fallback) {
  if (value === void 0 || value === null) return fallback;
  if (typeof value === "string" && TONES.includes(value)) return value;
  warnInvalid(ctx, component, "tone");
  return fallback;
}
function setToneClass(el, tone) {
  for (const t of TONES) el.classList.toggle(`oui3-tone-${t}`, t === tone);
}
function fadeIn(ctx, el, ms = 250) {
  el.style.opacity = "0";
  return tween(ctx.loop, {
    from: 0,
    to: 1,
    ms,
    onUpdate: (v) => el.style.opacity = String(+v.toFixed(3)),
    onDone: () => el.style.opacity = ""
  });
}
var nodeProps = z2.object({
  text: z2.string(),
  /** Top-left corner in Paper units. */
  at: vec2Schema,
  /** `[w, h]` in Paper units (default [110, 34]). */
  size: vec2Schema.optional(),
  tone: toneSchema.optional()
});
var NODE_DEFAULT_SIZE = [110, 34];
var FONT = 14;
var GLYPH = 0.5;
var PAD = 8;
var node = {
  kind: "svg",
  create(ctx) {
    const g = document.createElementNS(SVG_NS$1, "g");
    g.setAttribute("class", "oui3-node");
    const box = document.createElementNS(SVG_NS$1, "path");
    box.setAttribute("class", "oui3-node-box");
    box.setAttribute("fill-opacity", "0.25");
    box.setAttribute("stroke-width", "2");
    const text = document.createElementNS(SVG_NS$1, "text");
    text.setAttribute("class", "oui3-node-text");
    text.setAttribute("text-anchor", "middle");
    text.setAttribute("dominant-baseline", "central");
    text.setAttribute("font-size", String(FONT));
    g.append(box, text);
    return {
      g,
      box,
      text,
      ctx,
      paper: ctx.paper,
      rect: {
        x: 0,
        y: 0,
        w: NODE_DEFAULT_SIZE[0],
        h: NODE_DEFAULT_SIZE[1]
      },
      ids: [],
      drawnKey: "",
      stopFade: fadeIn(ctx, g)
    };
  },
  update(inst, props, ctx) {
    const at = readPoint(props.at);
    if (at.invalid) warnInvalid(ctx, "Node", "at");
    const [x, y] = at.value ?? [0, 0];
    const size = readNodeSize(ctx, props.size);
    const tone = readTone(ctx, "Node", props.tone, "sky");
    setToneClass(inst.g, tone);
    const label2 = typeof props.text === "string" ? props.text : "";
    const r = inst.rect;
    const moved = r.x !== x || r.y !== y || r.w !== size[0] || r.h !== size[1];
    Object.assign(r, {
      x,
      y,
      w: size[0],
      h: size[1]
    });
    const key = `${x},${y},${size[0]},${size[1]}|${label2}`;
    if (key !== inst.drawnKey) {
      inst.drawnKey = key;
      const seed = ctx.element?.componentId ?? "node";
      inst.box.setAttribute("d", wobble(roundedRectPoints(x, y, r.w, r.h, 8), seed));
      drawLabel(inst.text, label2, x + r.w / 2, y + r.h / 2, r.w);
    }
    const ids = [.../* @__PURE__ */ new Set([ctx.element?.statementId, ctx.element?.componentId])].filter((id) => !!id);
    const idsChanged = ids.join("\n") !== inst.ids.join("\n");
    if (idsChanged) unregister(inst);
    if (inst.paper) for (const id of ids) inst.paper.nodes.set(id, r);
    inst.ids = ids;
    inst.paper?.setExtent(inst, { ...r });
    if ((moved || idsChanged) && inst.paper) inst.paper.changed();
  },
  dispose(inst) {
    inst.stopFade();
    unregister(inst);
    inst.paper?.setExtent(inst, null);
    inst.paper?.changed();
  },
  node: (inst) => inst.g
};
function unregister(inst) {
  if (!inst.paper) return;
  for (const id of inst.ids) if (inst.paper.nodes.get(id) === inst.rect) inst.paper.nodes.delete(id);
  inst.ids = [];
}
function readNodeSize(ctx, value) {
  if (value === void 0 || value === null) return [...NODE_DEFAULT_SIZE];
  const valid = Array.isArray(value) && value.length === 2;
  const w = readNumber(valid ? value[0] : void 0, NODE_DEFAULT_SIZE[0], 4, 4e3);
  const h = readNumber(valid ? value[1] : void 0, NODE_DEFAULT_SIZE[1], 4, 4e3);
  if (!valid || w.invalid || h.invalid) warnInvalid(ctx, "Node", "size");
  return [w.value, h.value];
}
function drawLabel(el, label2, cx, cy, w) {
  el.replaceChildren();
  el.setAttribute("x", String(cx));
  el.setAttribute("y", String(cy));
  const lines = label2.length * FONT * GLYPH <= w - PAD * 2 ? [label2] : splitInTwo(label2);
  lines.forEach((line, i) => {
    const span = document.createElementNS(SVG_NS$1, "tspan");
    span.setAttribute("x", String(cx));
    const offset = lines.length === 1 ? 0 : (i - 0.5) * 1.1;
    span.setAttribute("dy", i === 0 ? `${offset}em` : "1.1em");
    span.textContent = line;
    el.append(span);
  });
}
function splitInTwo(label2) {
  const mid = label2.length / 2;
  let best = -1;
  for (let i = 0; i < label2.length; i++) if (label2[i] === " " && (best < 0 || Math.abs(i - mid) < Math.abs(best - mid))) best = i;
  if (best < 0) return [label2];
  return [label2.slice(0, best), label2.slice(best + 1)];
}
var Node = defineComponent2({
  name: "Node",
  props: nodeProps,
  description: 'A hand-drawn labelled box in a Paper diagram: Node("API", [x, y] top-left, [w, h] = [110, 34], tone = "sky"|"mint"|"peach"|"lilac"|"lemon"|"ink"). Join Nodes with Arrow.',
  component: node
});
var SVG_NS = "http://www.w3.org/2000/svg";
var paperOptionsSchema = z2.object({
  /** Drawing width in Paper units (default 400). */
  width: z2.number().optional(),
  /** Drawing height in Paper units (default 220). */
  height: z2.number().optional()
});
var paperProps = z2.object({
  /** The small top bar, e.g. "request map". */
  title: z2.string().optional(),
  /** The big hand-drawn heading. */
  heading: z2.string().optional(),
  children: z2.array(z2.any()),
  options: paperOptionsSchema.optional()
});
var zones = /* @__PURE__ */ new WeakMap();
function positionOnPaper(paper2, el, at) {
  const zone = zones.get(paper2);
  if (!zone) return;
  if (at) {
    if (el.parentElement !== zone.overlay) zone.overlay.appendChild(el);
    const { left, top } = paper2.toPercent(at);
    el.style.position = "absolute";
    el.style.left = left;
    el.style.top = top;
    el.classList.add("oui3-on-paper");
  } else {
    if (el.parentElement === zone.overlay) zone.flow.appendChild(el);
    el.style.position = "";
    el.style.left = "";
    el.style.top = "";
    el.classList.remove("oui3-on-paper");
  }
}
var pct = (v) => `${+v.toFixed(4)}%`;
var paper = {
  kind: "html",
  create() {
    const el = document.createElement("div");
    el.className = "oui3-paper oui3-grid-paper";
    const titleEl = document.createElement("div");
    titleEl.className = "oui3-paper-title";
    const headingEl = document.createElement("div");
    headingEl.className = "oui3-paper-heading";
    const drawing = document.createElement("div");
    drawing.className = "oui3-paper-drawing";
    const svg = document.createElementNS(SVG_NS, "svg");
    svg.setAttribute("class", "oui3-paper-svg");
    svg.setAttribute("width", "100%");
    svg.setAttribute("preserveAspectRatio", "xMidYMid meet");
    const layer = document.createElementNS(SVG_NS, "g");
    layer.setAttribute("class", "oui3-paper-layer");
    svg.append(layer);
    const overlay = document.createElement("div");
    overlay.className = "oui3-paper-overlay";
    drawing.append(svg, overlay);
    const flow = document.createElement("div");
    flow.className = "oui3-paper-flow";
    el.append(titleEl, headingEl, drawing, flow);
    const listeners = /* @__PURE__ */ new Set();
    const inst = {
      el,
      titleEl,
      headingEl,
      svg,
      layer,
      overlay,
      flow,
      requestedWidth: 400,
      requestedHeight: 220,
      width: 400,
      height: 220,
      extents: /* @__PURE__ */ new Map(),
      listeners
    };
    inst.handle = {
      svg,
      nodes: /* @__PURE__ */ new Map(),
      toPercent: ([x, y]) => ({
        left: pct(x / inst.width * 100),
        top: pct(y / inst.height * 100)
      }),
      changed() {
        for (const fn of [...listeners]) fn();
      },
      subscribe(fn) {
        listeners.add(fn);
        return () => void listeners.delete(fn);
      },
      setExtent(owner, box) {
        if (box) inst.extents.set(owner, box);
        else inst.extents.delete(owner);
        fit(inst);
      }
    };
    zones.set(inst.handle, {
      overlay,
      flow
    });
    fit(inst, true);
    return inst;
  },
  update(inst, props, ctx) {
    setText(inst.titleEl, props.title);
    setText(inst.headingEl, props.heading);
    const opts = readOptions(paperOptionsSchema, props.options);
    if (opts.invalid) warnInvalid(ctx, "Paper", "options");
    inst.requestedWidth = readSide(ctx, opts.value.width, 400, "width");
    inst.requestedHeight = readSide(ctx, opts.value.height, 220, "height");
    fit(inst);
  },
  dispose(inst) {
    inst.listeners.clear();
    inst.handle.nodes.clear();
    inst.extents.clear();
  },
  node: (inst) => inst.el,
  childHost: (inst) => ({
    layer: "svg",
    parent: inst.layer,
    html: inst.flow
  }),
  childContext: (inst) => ({
    paper: inst.handle,
    figure: null
  })
};
function fit(inst, force = false) {
  let right = 0;
  let bottom = 0;
  for (const b of inst.extents.values()) {
    right = Math.max(right, b.x + b.w);
    bottom = Math.max(bottom, b.y + b.h);
  }
  const width = Math.max(inst.requestedWidth, Math.ceil(right + 8));
  const height = Math.max(inst.requestedHeight, Math.ceil(bottom + 8));
  if (!force && width === inst.width && height === inst.height) return;
  inst.width = width;
  inst.height = height;
  inst.svg.setAttribute("viewBox", `0 0 ${width} ${height}`);
  inst.el.style.setProperty("--oui3-paper-aspect", `${width} / ${height}`);
  if (!force) inst.handle.changed();
}
function setText(el, value) {
  const text = typeof value === "string" ? value : "";
  if (el.textContent !== text) el.textContent = text;
  el.hidden = !text;
}
function readSide(ctx, value, fallback, what) {
  const r = readNumber(value, fallback, 10, 4e3);
  if (r.invalid) warnInvalid(ctx, "Paper", what);
  return r.value;
}
var Paper$1 = defineComponent2({
  name: "Paper",
  props: paperProps,
  description: 'A sheet of grid paper for 2D sketch diagrams: Paper("small title", "Big heading", [nodes, arrows, badges], { width: 400, height: 220 }). Children use Paper units, (0,0) top-left.',
  component: paper
});
var floatingAtSchema = z2.union([vec3Schema, vec2Schema]);
var NOTE_COLORS = [
  "lemon",
  "peach",
  "mint",
  "sky",
  "lilac"
];
var noteProps = z2.object({
  text: z2.string(),
  at: floatingAtSchema,
  color: z2.enum(NOTE_COLORS).optional()
});
function readFloatingAt(value) {
  if (!Array.isArray(value) || value.length !== 2 && value.length !== 3) return null;
  return value.every((v) => typeof v === "number" && Number.isFinite(v)) ? value : null;
}
function createFloating(ctx, el) {
  const f2 = {
    el,
    ctx,
    at: null,
    unsubscribe: () => {
    }
  };
  const paper2 = ctx.paper;
  if (paper2 && !ctx.figure) f2.unsubscribe = paper2.subscribe(() => placeFloating(f2));
  return f2;
}
function setFloatingAt(f2, component, value) {
  const at = readFloatingAt(value);
  if (value !== void 0 && value !== null && !at) warnInvalid(f2.ctx, component, "at");
  f2.at = at;
  placeFloating(f2);
}
function placeFloating(f2) {
  const { ctx, el, at } = f2;
  const obj = ctx.figure?.css2d.objectFor(el);
  if (obj) {
    obj.position.set(at?.[0] ?? 0, at?.[1] ?? 0, at?.[2] ?? 0);
    ctx.loop.invalidate();
    return;
  }
  if (ctx.paper) positionOnPaper(ctx.paper, el, at ? [at[0], at[1]] : null);
}
var Note = defineComponent2({
  name: "Note",
  props: noteProps,
  description: 'A sticky note: Note("text", at, color = "lemon"|"peach"|"mint"|"sky"|"lilac"). In a Figure `at` is a 3D point; in a Paper, [x, y] in Paper units.',
  component: {
    kind: "html",
    create(ctx) {
      const el = document.createElement("div");
      el.className = "oui3-note";
      const typer = createTypewriter(ctx.loop, (text) => {
        el.textContent = text;
        ctx.loop.invalidate();
      });
      return Object.assign(createFloating(ctx, el), { typer });
    },
    update(f2, props, ctx) {
      f2.typer.set(typeof props.text === "string" ? props.text : "", ctx.view.isStreaming);
      let color = "lemon";
      if (typeof props.color === "string" && NOTE_COLORS.includes(props.color)) color = props.color;
      else if (props.color !== void 0 && props.color !== null) warnInvalid(ctx, "Note", "color");
      for (const c of NOTE_COLORS) f2.el.classList.toggle(`oui3-note-${c}`, c === color);
      setFloatingAt(f2, "Note", props.at);
    },
    dispose(f2) {
      f2.unsubscribe();
      f2.typer.stop();
    },
    node: (f2) => f2.el
  }
});
var Badge = defineComponent2({
  name: "Badge",
  props: z2.object({
    n: z2.number(),
    at: floatingAtSchema
  }),
  description: "A numbered step circle: Badge(1, at). In a Figure `at` is a 3D point; in a Paper, [x, y] in Paper units (the circle is centred there).",
  component: {
    kind: "html",
    create(ctx) {
      const el = document.createElement("div");
      el.className = "oui3-badge";
      return createFloating(ctx, el);
    },
    update(f2, props, ctx) {
      let text = "";
      if (typeof props.n === "number" && Number.isFinite(props.n)) text = String(props.n);
      else if (typeof props.n === "string") text = props.n;
      else if (props.n !== void 0 && props.n !== null) warnInvalid(ctx, "Badge", "n");
      f2.el.textContent = text;
      setFloatingAt(f2, "Badge", props.at);
    },
    dispose(f2) {
      f2.unsubscribe();
    },
    node: (f2) => f2.el
  }
});
var COORD_MAX = SIZE_MAX;
function validPoints(value, n) {
  if (!Array.isArray(value)) return {
    points: [],
    dropped: value != null
  };
  const points = [];
  let dropped = false;
  for (const p of value) if (Array.isArray(p) && p.length >= n && p.slice(0, n).every((v) => typeof v === "number" && Number.isFinite(v))) points.push(p.slice(0, n).map((v) => Math.max(-COORD_MAX, Math.min(COORD_MAX, v))));
  else dropped = true;
  return {
    points,
    dropped
  };
}
var keyOf = (points) => points.map((p) => p.map(k).join(",")).join(";");
var Tube = defineComponent2({
  name: "Tube",
  props: z2.object({
    points: z2.array(vec3Schema),
    radius: z2.number().optional(),
    ...partTail
  }),
  description: "A round pipe through 3D points [[x,y,z], …] with a radius: wires, cables, ducts, hoses, bent rods.",
  component: partComponent("Tube", partOptionsSchema, (props, _options, warn) => {
    const { points, dropped } = validPoints(props.points, 3);
    if (dropped) warn("points");
    const radius = readSizeNumber(props.radius, 0.05);
    if (radius.invalid) warn("radius");
    if (points.length < 2) {
      warn("points (a Tube needs at least 2)");
      return null;
    }
    return {
      key: `tube:${k(radius.value)}:${keyOf(points)}`,
      make: () => {
        const curve = new THREE.CatmullRomCurve3(points.map((p) => new THREE.Vector3(p[0], p[1], p[2])), false, "centripetal");
        const segments = Math.min(512, Math.max(16, points.length * 16));
        return new THREE.TubeGeometry(curve, segments, radius.value, 16, false);
      }
    };
  })
});
var latheOptionsSchema = cylOptionsSchema.pick({
  axis: true,
  segments: true
}).extend({
  /** Wall thickness for hollow turned shells (nozzles, housings, bottles, domes, bells). */
  thick: z2.number().optional(),
  /** Sweep angle in degrees (1..360, default 360); below 360 slices a solid cutaway shell. */
  arc: z2.number().optional(),
  /** Start angle in degrees for a partial arc. */
  arcStart: z2.number().optional()
}).extend(partOptionsSchema.shape);
var latheProps = z2.object({
  profile: z2.array(vec2Schema),
  ...partTail,
  options: latheOptionsSchema.optional()
});
function thickenProfile(profile, thick) {
  const outer = profile.map(([r, y]) => [Math.max(0, r), y]);
  if (!(thick > 1e-5)) {
    const first = outer[0];
    const last = outer[outer.length - 1];
    const closed = [...outer];
    if (last[0] > 1e-5) closed.push([0, last[1]]);
    if (first[0] > 1e-5) closed.push([0, first[1]]);
    closed.push([first[0], first[1]]);
    return closed;
  }
  const inner = outer.map(([r, y], i) => {
    const prev = outer[Math.max(0, i - 1)];
    const next = outer[Math.min(outer.length - 1, i + 1)];
    const dr = next[0] - prev[0];
    const dy = next[1] - prev[1];
    const len = Math.hypot(dr, dy) || 1;
    const nr = dy / len;
    const ny = -dr / len;
    return [Math.max(0, r - nr * thick), y - ny * thick];
  });
  return [
    ...outer,
    ...inner.reverse(),
    [outer[0][0], outer[0][1]]
  ];
}
var Lathe = defineComponent2({
  name: "Lathe",
  props: latheProps,
  description: "A round shape spun from a side profile [[radius, y], …] bottom to top (options: axis, thick for hollow walls, arc < 360 for solid cutaway shells): any form that is round in cross-section.",
  component: partComponent("Lathe", latheOptionsSchema, (props, options, warn) => {
    const { points, dropped } = validPoints(props.profile, 2);
    if (dropped) warn("profile");
    const profile = points.map(([r, y]) => [Math.abs(r), y]);
    if (profile.length < 2) {
      warn("profile (a Lathe needs at least 2 points)");
      return null;
    }
    const segments = Math.round(readNumber(options.segments, 48, 3, 128).value);
    const thick = readNumber(options.thick, 0, 0, 1e3).value;
    const arc = readNumber(options.arc, 360, 1, 360).value;
    const arcStart = options.arcStart !== void 0 ? readNumber(options.arcStart, 0, -360, 360).value : void 0;
    if (!(thick > 1e-5) && arc >= 359.999) return {
      key: `lathe:${segments}:${keyOf(profile)}`,
      make: () => new THREE.LatheGeometry(profile.map(([r, y]) => new THREE.Vector2(r, y)), segments),
      orient: (mesh) => orientToAxis(mesh, options.axis)
    };
    return {
      key: `lathe-cad:${segments}:${k(thick)}:${k(arc)}:${arcStart === void 0 ? "auto" : k(arcStart)}:${keyOf(profile)}`,
      make: () => revolveClosedProfile(thickenProfile(profile, thick), {
        segments,
        arc,
        arcStart
      }),
      orient: (mesh) => orientToAxis(mesh, options.axis)
    };
  })
});
var extrudeOptionsSchema = partOptionsSchema.extend({
  /** Extrusion thickness axis (default z: vertical plate; "y" lies flat horizontally; "x" faces sideways). */
  axis: z2.enum([
    "x",
    "y",
    "z"
  ]).optional()
});
var Extrude = defineComponent2({
  name: "Extrude",
  props: z2.object({
    outline: z2.array(vec2Schema),
    depth: z2.number().optional(),
    ...partTail,
    options: extrudeOptionsSchema.optional()
  }),
  description: 'A flat outline [[x, y], …] given thickness `depth` (default along z; options.axis: "y" lays it flat horizontally in x–z, "x" stands it sideways; options.bevel rounds edges; options.mirror adds a symmetric twin): any form with a flat outline, from panels and walls to leaf or wing shapes.',
  component: partComponent("Extrude", extrudeOptionsSchema, (props, options, warn) => {
    const { points, dropped } = validPoints(props.outline, 2);
    if (dropped) warn("outline");
    const depth = readSizeNumber(props.depth, 0.1);
    if (depth.invalid) warn("depth");
    if (points.length < 3) {
      warn("outline (an Extrude needs at least 3 points)");
      return null;
    }
    const bevel = Math.min(readNumber(options.bevel, 0, 0, 1e3).value, depth.value / 2);
    return {
      key: `extrude:${k(depth.value)}:${k(bevel)}:${keyOf(points)}`,
      make: () => {
        const shape = new THREE.Shape(points.map(([x, y]) => new THREE.Vector2(x, y)));
        const geometry = new THREE.ExtrudeGeometry(shape, {
          depth: depth.value,
          bevelEnabled: bevel > 0,
          bevelSize: bevel,
          bevelThickness: bevel,
          bevelSegments: 3,
          curveSegments: 12
        });
        geometry.translate(0, 0, -depth.value / 2);
        return geometry;
      },
      orient: (mesh) => {
        if (options.axis === "y") mesh.rotation.set(Math.PI / 2, 0, 0);
        else if (options.axis === "x") mesh.rotation.set(0, -Math.PI / 2, 0);
        else mesh.rotation.set(0, 0, 0);
      }
    };
  })
});
var layoutSchema = z2.object({
  /** Copies evenly around a circle of `radius` about `axis` (default y), across `arc` degrees (default 360). */
  ring: z2.object({
    radius: z2.number(),
    axis: z2.enum([
      "x",
      "y",
      "z"
    ]).optional(),
    arc: z2.number().optional()
  }).optional(),
  /** Copies in a row, each `step` further along. */
  line: z2.object({ step: vec3Schema }).optional()
});
var repeatOptionsSchema = partOptionsSchema.extend({
  spin: z2.number().optional(),
  spinAxis: z2.enum([
    "x",
    "y",
    "z"
  ]).optional(),
  explode: z2.number().optional()
});
var repeatProps = z2.object({
  /** The part to copy (a statement name). */
  part: z2.any(),
  count: z2.number(),
  layout: layoutSchema.optional(),
  at: vec3Schema.optional(),
  options: repeatOptionsSchema.optional()
});
var RADIAL = {
  y: new THREE.Vector3(1, 0, 0),
  x: new THREE.Vector3(0, 1, 0),
  z: new THREE.Vector3(0, 1, 0)
};
var AXIS = {
  x: new THREE.Vector3(1, 0, 0),
  y: new THREE.Vector3(0, 1, 0),
  z: new THREE.Vector3(0, 0, 1)
};
function shareCopy(source, part) {
  let copy;
  if (source.isMesh) {
    const mesh = source;
    const m = new THREE.Mesh(mesh.geometry, mesh.material);
    m.renderOrder = mesh.renderOrder;
    if (mesh.userData.oui3Outline) {
      m.raycast = () => {
      };
      m.userData.oui3Outline = true;
      m.userData.oui3NoBounds = true;
    }
    copy = m;
  } else if (source.isCSS2DObject) return new THREE.Object3D();
  else copy = new THREE.Group();
  copy.name = source.name;
  copy.visible = source.visible;
  if (!source.matrixAutoUpdate) {
    copy.matrixAutoUpdate = false;
    copy.matrix.copy(source.matrix);
  } else {
    copy.position.copy(source.position);
    copy.quaternion.copy(source.quaternion);
    copy.scale.copy(source.scale);
  }
  if (source.userData.oui3Part) copy.userData.oui3Part = part;
  for (const child of source.children) copy.add(shareCopy(child, part));
  return copy;
}
function signatureOf(obj) {
  const parts = [];
  obj.updateMatrix();
  obj.traverse((o) => {
    o.updateMatrix();
    const mesh = o;
    const mat = mesh.material;
    parts.push(`${o.id}:${o.visible}:${mesh.geometry?.uuid ?? ""}:${mat?.uuid ?? ""}:${o.matrix.elements.map((e) => e.toFixed(5)).join(",")}`);
  });
  return parts.join("|");
}
var repeat = {
  kind: "object3d",
  create(ctx) {
    const part = createPart("Repeat", null);
    const spinner = new THREE.Group();
    spinner.name = "spinner";
    part.root.add(spinner);
    const templateHost = new THREE.Group();
    templateHost.name = "repeat-template";
    enterAnimation(part, ctx);
    return {
      part,
      spinner,
      templateHost,
      clones: [],
      signature: "",
      ids: [],
      stopSpin: () => {
      },
      spinKey: ""
    };
  },
  update(inst, props, ctx, prev) {
    const opts = readOptions(repeatOptionsSchema, props.options);
    if (opts.invalid) warnInvalid(ctx, "Repeat", "options");
    applyPartCommon(inst.part, props, ctx, prev, opts.value);
    ctx.mountChildren(props.part, {
      layer: "object3d",
      parent: inst.templateHost
    }, { inTemplate: true });
    const template = inst.templateHost.children[0] ?? null;
    let count = 0;
    if (typeof props.count === "number" && Number.isFinite(props.count)) {
      count = Math.round(props.count);
      if (count > 256) {
        warnInvalid(ctx, "Repeat", `count (at most 256)`);
        count = 256;
      }
      if (count < 1) count = 0;
    } else if (props.count !== void 0) warnInvalid(ctx, "Repeat", "count");
    const signature = template ? signatureOf(template) : "";
    if (signature !== inst.signature || !template) {
      for (const c of inst.clones) c.removeFromParent();
      inst.clones = [];
      inst.signature = signature;
    }
    if (template) {
      const templatePart = template.userData.oui3Part;
      while (inst.clones.length < count) {
        const copy = shareCopy(template, templatePart);
        inst.spinner.add(copy);
        inst.clones.push(copy);
      }
    }
    while (inst.clones.length > count) inst.clones.pop().removeFromParent();
    if (template) layout(inst, template, props.layout);
    const spin = readNumber(opts.value.spin, 0, -60, 60).value;
    const axis = opts.value.spinAxis ?? "y";
    const spinKey = `${spin}:${axis}`;
    if (spinKey !== inst.spinKey) {
      inst.spinKey = spinKey;
      inst.stopSpin();
      inst.spinner.rotation.set(0, 0, 0);
      inst.stopSpin = applySpin(inst.spinner, spin, axis, ctx.loop);
    }
    applyExplode(inst.spinner, readNumber(opts.value.explode, 0, 0, 1).value);
    const node2 = props.part;
    const ids = [.../* @__PURE__ */ new Set([node2?.statementId, node2?.componentId])].filter(Boolean);
    const first = inst.clones[0];
    for (const id of inst.ids) if (!ids.includes(id)) clearId(ctx.parts, id, inst);
    for (const id of ids) if (first) ctx.parts.set(id, first);
    else clearId(ctx.parts, id, inst);
    inst.ids = ids;
    ctx.figure?.boundsChanged();
    ctx.loop.invalidate();
  },
  dispose(inst, ctx) {
    inst.stopSpin();
    for (const id of inst.ids) clearId(ctx.parts, id, inst);
    ctx.mountChildren(null, {
      layer: "object3d",
      parent: inst.templateHost
    });
    for (const c of inst.clones) c.removeFromParent();
    inst.clones = [];
    disposePart(inst.part, ctx);
  },
  node: (inst) => inst.part.root
};
function clearId(parts, id, inst) {
  const current = parts.get(id);
  if (current && inst.clones.includes(current)) parts.set(id, void 0);
}
function layout(inst, template, value) {
  const parsed = layoutSchema.safeParse(value ?? {});
  const spec = parsed.success ? parsed.data : {};
  const n = inst.clones.length;
  const basePos = template.position.clone();
  const baseQuat = template.quaternion.clone();
  if (spec.ring) {
    const radius = readNumber(spec.ring.radius, 1, 0, 1e3).value;
    const axis = spec.ring.axis ?? "y";
    const arcDeg = readNumber(spec.ring.arc, 360, 1, 360).value;
    const arcRad = THREE.MathUtils.degToRad(arcDeg);
    const stepDenominator = arcDeg >= 359.999 ? n : Math.max(1, n - 1);
    inst.clones.forEach((clone2, i) => {
      const angle = n <= 1 ? 0 : i / stepDenominator * arcRad;
      const turn = new THREE.Quaternion().setFromAxisAngle(AXIS[axis], angle);
      setRest(clone2, basePos.clone().addScaledVector(RADIAL[axis], radius).applyQuaternion(turn));
      clone2.quaternion.copy(turn).multiply(baseQuat);
    });
    return;
  }
  let step2;
  if (spec.line) step2 = new THREE.Vector3(...readVec3(spec.line.step, [
    1,
    0,
    0
  ]).value);
  else {
    const size = new THREE.Box3().setFromObject(template).getSize(new THREE.Vector3());
    step2 = new THREE.Vector3(Math.max(size.x * 1.25, 0.1), 0, 0);
  }
  inst.clones.forEach((clone2, i) => {
    setRest(clone2, basePos.clone().addScaledVector(step2, i));
    clone2.quaternion.copy(baseQuat);
  });
}
function setRest(obj, pos) {
  obj.userData.oui3Rest = pos.clone();
  obj.position.copy(pos);
}
var Repeat$1 = defineComponent2({
  name: "Repeat",
  props: repeatProps,
  description: "N copies of one part, in a ring (layout.ring: { radius, axis }) or a line (layout.line: { step }): anything repeated around a circle or along a row.",
  component: repeat
});
var endSchema = z2.union([vec2Schema, z2.any()]);
var arrowProps = z2.object({
  /** A point `[x, y]` or a Node reference. */
  from: endSchema,
  /** A point `[x, y]` or a Node reference. */
  to: endSchema,
  tone: toneSchema.optional()
});
var HEAD_LENGTH = 9;
var HEAD_HALF_WIDTH = 5;
var DRAW_MS = 300;
var arrow = {
  kind: "svg",
  create(ctx) {
    const g = document.createElementNS(SVG_NS$1, "g");
    g.setAttribute("class", "oui3-arrow");
    g.setAttribute("display", "none");
    const line = document.createElementNS(SVG_NS$1, "path");
    line.setAttribute("class", "oui3-arrow-line");
    const head = document.createElementNS(SVG_NS$1, "path");
    head.setAttribute("class", "oui3-arrow-head");
    for (const p of [line, head]) {
      p.setAttribute("fill", "none");
      p.setAttribute("stroke-width", "2");
      p.setAttribute("stroke-linecap", "round");
      p.setAttribute("stroke-linejoin", "round");
    }
    g.append(line, head);
    const inst = {
      g,
      line,
      head,
      ctx,
      paper: ctx.paper,
      from: null,
      to: null,
      drawn: 0,
      shown: false,
      unsubscribe: () => {
      },
      stopDraw: () => {
      }
    };
    if (ctx.paper) inst.unsubscribe = ctx.paper.subscribe(() => route(inst));
    return inst;
  },
  update(inst, props, ctx) {
    inst.from = readEnd(ctx, props.from);
    inst.to = readEnd(ctx, props.to);
    setToneClass(inst.g, readTone(ctx, "Arrow", props.tone, "ink"));
    route(inst);
  },
  dispose(inst) {
    inst.unsubscribe();
    inst.stopDraw();
  },
  node: (inst) => inst.g
};
function readEnd(ctx, value) {
  if (isElementNode(value)) {
    const id = value.statementId ?? value.componentId;
    return id ? { id } : null;
  }
  if (typeof value === "string") return value ? { id: value } : null;
  const p = readPoint(value);
  if (p.invalid) warnInvalid(ctx, "Arrow", "from/to");
  return p.value ? { point: p.value } : null;
}
var centre = (b) => [b.x + b.w / 2, b.y + b.h / 2];
function edgePoint(box, ux, uy, gap) {
  const [cx, cy] = centre(box);
  const tx = ux === 0 ? Infinity : box.w / 2 / Math.abs(ux);
  const ty = uy === 0 ? Infinity : box.h / 2 / Math.abs(uy);
  const t = Math.min(tx, ty) + gap;
  return [cx + ux * t, cy + uy * t];
}
function route(inst) {
  const ends = resolveEnds(inst);
  if (!ends) {
    hide(inst);
    return;
  }
  const [a, b] = ends;
  const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
  if (!(len > 0.5)) {
    hide(inst);
    return;
  }
  const seed = inst.ctx.element?.componentId ?? "arrow";
  inst.line.setAttribute("d", wobble([a, b], seed));
  inst.line.dataset.length = String(len);
  const ux = (b[0] - a[0]) / len;
  const uy = (b[1] - a[1]) / len;
  const bx = b[0] - ux * HEAD_LENGTH;
  const by = b[1] - uy * HEAD_LENGTH;
  const nx = -uy * HEAD_HALF_WIDTH;
  const ny = ux * HEAD_HALF_WIDTH;
  inst.head.setAttribute("d", wobble([
    [bx + nx, by + ny],
    b,
    [bx - nx, by - ny]
  ], seed, 0));
  inst.g.removeAttribute("display");
  if (!inst.shown) {
    inst.shown = true;
    inst.drawn = 0;
    inst.stopDraw();
    inst.stopDraw = tween(inst.ctx.loop, {
      from: 0,
      to: 1,
      ms: DRAW_MS,
      onUpdate: (v) => {
        inst.drawn = v;
        applyDraw(inst);
      }
    });
  }
  applyDraw(inst);
  inst.ctx.loop.invalidate();
}
function resolveEnds(inst) {
  const { from, to, paper: paper2 } = inst;
  if (!from || !to) return null;
  const boxOf = (end) => end && "id" in end ? paper2?.nodes.get(end.id) : void 0;
  const fromBox = boxOf(from);
  const toBox = boxOf(to);
  if ("id" in from && !fromBox) return null;
  if ("id" in to && !toBox) return null;
  const ca = fromBox ? centre(fromBox) : from.point;
  const cb = toBox ? centre(toBox) : to.point;
  const len = Math.hypot(cb[0] - ca[0], cb[1] - ca[1]);
  if (!(len > 0)) return null;
  const ux = (cb[0] - ca[0]) / len;
  const uy = (cb[1] - ca[1]) / len;
  return [fromBox ? edgePoint(fromBox, ux, uy, 6) : ca, toBox ? edgePoint(toBox, -ux, -uy, 6) : cb];
}
function applyDraw(inst) {
  if (inst.drawn >= 1) {
    inst.line.removeAttribute("stroke-dasharray");
    inst.line.removeAttribute("stroke-dashoffset");
    inst.head.removeAttribute("opacity");
    return;
  }
  const L = Number(inst.line.dataset.length) * 1.05 + 1;
  inst.line.setAttribute("stroke-dasharray", `${L} ${L}`);
  inst.line.setAttribute("stroke-dashoffset", String(+(L * (1 - inst.drawn)).toFixed(2)));
  inst.head.setAttribute("opacity", inst.drawn > 0.85 ? "1" : "0");
}
function hide(inst) {
  inst.g.setAttribute("display", "none");
  inst.shown = false;
  inst.stopDraw();
}
var Arrow = defineComponent2({
  name: "Arrow",
  props: arrowProps,
  description: `A hand-drawn arrow in a Paper diagram: Arrow(fromNode, toNode, tone = "ink"). Each end is a Node or a point [x, y]; it meets the Nodes' edges.`,
  component: arrow
});
var photoProps = z2.object({
  /** An image URL, or a search phrase the host resolves to one. */
  source: z2.string(),
  caption: z2.string().optional(),
  /** Rotation in degrees (default 0). */
  tilt: z2.number().optional()
});
var memo = /* @__PURE__ */ new WeakMap();
function resolveOnce(ctx, phrase) {
  let map = memo.get(ctx.parts);
  if (!map) memo.set(ctx.parts, map = /* @__PURE__ */ new Map());
  let promise = map.get(phrase);
  if (!promise) {
    promise = new Promise((resolve2) => resolve2(ctx.resolveImage(phrase)));
    map.set(phrase, promise);
  }
  return promise;
}
var isUrl = (s) => /^(https?:|data:)/i.test(s.trim());
var photo = {
  kind: "html",
  create(ctx) {
    const el = document.createElement("figure");
    el.className = "oui3-photo";
    const tape = document.createElement("span");
    tape.className = "oui3-photo-tape";
    const frame = document.createElement("div");
    frame.className = "oui3-photo-frame";
    const img = document.createElement("img");
    img.className = "oui3-photo-img";
    img.alt = "";
    img.hidden = true;
    const placeholder = makePlaceholder(ctx.element?.componentId ?? "photo");
    frame.append(placeholder, img);
    const captionEl = document.createElement("figcaption");
    captionEl.className = "oui3-photo-caption";
    el.append(tape, frame, captionEl);
    const inst = {
      el,
      img,
      placeholder,
      captionEl,
      ctx,
      source: "",
      token: 0,
      timer: null,
      disposed: false
    };
    img.addEventListener("load", () => {
      if (img.dataset.src === img.getAttribute("src")) show(inst, "loaded");
    });
    img.addEventListener("error", () => {
      if (img.dataset.src === img.getAttribute("src")) show(inst, "failed");
    });
    show(inst, "placeholder");
    return inst;
  },
  update(inst, props, ctx) {
    const caption = typeof props.caption === "string" ? props.caption : "";
    inst.captionEl.textContent = caption;
    inst.captionEl.hidden = !caption;
    inst.img.alt = caption;
    const tilt = readNumber(props.tilt, 0, -180, 180);
    if (tilt.invalid) warnInvalid(ctx, "Photo", "tilt");
    inst.el.style.transform = tilt.value ? `rotate(${tilt.value}deg)` : "";
    const source = typeof props.source === "string" ? props.source.trim() : "";
    const partial = ctx.element?.partial ?? ctx.view.isStreaming;
    if (source === inst.source) {
      if (inst.timer && !partial) {
        clearTimer(inst);
        resolve(inst, source);
      }
      return;
    }
    inst.source = source;
    inst.token++;
    clearTimer(inst);
    if (!source) return show(inst, "placeholder");
    if (isUrl(source)) return load(inst, source);
    if (!ctx.resolveImage) return show(inst, "placeholder");
    show(inst, "placeholder");
    if (partial) inst.timer = setTimeout(() => {
      inst.timer = null;
      resolve(inst, source);
    }, 300);
    else resolve(inst, source);
  },
  dispose(inst) {
    inst.disposed = true;
    inst.token++;
    clearTimer(inst);
  },
  node: (inst) => inst.el
};
function clearTimer(inst) {
  if (inst.timer) clearTimeout(inst.timer);
  inst.timer = null;
}
function resolve(inst, phrase) {
  const token = inst.token;
  const current = () => !inst.disposed && inst.token === token;
  resolveOnce(inst.ctx, phrase).then((url) => {
    if (!current()) return;
    if (typeof url === "string" && url) load(inst, url);
    else show(inst, "failed");
  }, () => {
    if (current()) show(inst, "failed");
  });
}
function load(inst, url) {
  inst.img.dataset.src = url;
  inst.img.setAttribute("src", url);
  if (inst.img.complete && inst.img.naturalWidth > 0) show(inst, "loaded");
  else show(inst, "loading");
}
function show(inst, state) {
  inst.el.dataset.state = state;
  const loaded = state === "loaded";
  inst.img.hidden = !loaded;
  inst.placeholder.style.display = loaded ? "none" : "";
  if (state === "placeholder" || state === "failed") {
    inst.img.removeAttribute("src");
    delete inst.img.dataset.src;
  }
  inst.ctx.loop.invalidate();
}
function makePlaceholder(seed) {
  const svg = document.createElementNS(SVG_NS$1, "svg");
  svg.setAttribute("class", "oui3-photo-placeholder");
  svg.setAttribute("viewBox", "0 0 100 75");
  svg.setAttribute("preserveAspectRatio", "xMidYMid meet");
  const frame = document.createElementNS(SVG_NS$1, "path");
  frame.setAttribute("d", wobble(roundedRectPoints(4, 4, 92, 67, 4), seed));
  const hill = document.createElementNS(SVG_NS$1, "path");
  hill.setAttribute("d", wobble([
    [10, 62],
    [34, 38],
    [50, 52],
    [64, 42],
    [90, 62]
  ], `${seed}:hill`));
  const sun = document.createElementNS(SVG_NS$1, "circle");
  sun.setAttribute("cx", "74");
  sun.setAttribute("cy", "22");
  sun.setAttribute("r", "7");
  svg.append(frame, hill, sun);
  return svg;
}
var Photo = defineComponent2({
  name: "Photo",
  props: photoProps,
  description: 'A tilted polaroid photo: Photo("what it shows, as an image search phrase, or a URL", "caption", tilt = 0 degrees).',
  component: photo
});
var sketchProps = z2.object({
  text: z2.string(),
  /** Where the text starts (its baseline's left end), in Paper units. */
  at: vec2Schema,
  /** Font size in Paper units (default 17). */
  size: z2.number().optional()
});
var LINE_HEIGHT = 1.2;
var GLYPH_WIDTH = 0.5;
function sketchExtent(x, y, size, label2) {
  const lines = label2.split("\n");
  const longest = Math.max(0, ...lines.map((l) => l.length));
  const top = y - size;
  const bottom = y + (lines.length - 1) * LINE_HEIGHT * size + 0.3 * size;
  return {
    x,
    y: top,
    w: longest * GLYPH_WIDTH * size,
    h: bottom - top
  };
}
var Sketch = defineComponent2({
  name: "Sketch",
  props: sketchProps,
  description: 'Free hand-drawn text in a Paper diagram: Sketch("user taps play", [x, y], size = 17).',
  component: {
    kind: "svg",
    create(ctx) {
      const text = document.createElementNS(SVG_NS$1, "text");
      text.setAttribute("class", "oui3-sketch-text");
      return {
        text,
        drawnKey: "",
        stopFade: fadeIn(ctx, text),
        paper: ctx.paper
      };
    },
    update(inst, props, ctx) {
      const at = readPoint(props.at);
      if (at.invalid) warnInvalid(ctx, "Sketch", "at");
      const [x, y] = at.value ?? [0, 17];
      const size = readNumber(props.size, 17, 4, 400);
      if (size.invalid) warnInvalid(ctx, "Sketch", "size");
      const label2 = typeof props.text === "string" ? props.text : "";
      const key = `${x},${y},${size.value}|${label2}`;
      if (key === inst.drawnKey) return;
      inst.drawnKey = key;
      inst.paper?.setExtent(inst, sketchExtent(x, y, size.value, label2));
      const el = inst.text;
      el.setAttribute("x", String(x));
      el.setAttribute("y", String(y));
      el.setAttribute("font-size", String(size.value));
      el.replaceChildren();
      label2.split("\n").forEach((line, i) => {
        const span = document.createElementNS(SVG_NS$1, "tspan");
        span.setAttribute("x", String(x));
        if (i > 0) span.setAttribute("dy", "1.2em");
        span.textContent = line;
        el.append(span);
      });
    },
    dispose(inst) {
      inst.stopFade();
      inst.paper?.setExtent(inst, null);
    },
    node: (inst) => inst.text
  }
});
function slotted(base, replace) {
  const baseShape = base.props.shape;
  const shape = {};
  for (const key of Object.keys(baseShape)) {
    const make = replace[key];
    if (make) {
      let cached;
      Object.defineProperty(shape, key, {
        enumerable: true,
        configurable: true,
        get: () => cached ??= make()
      });
    } else shape[key] = baseShape[key];
  }
  for (const key of Object.keys(replace)) if (!(key in baseShape)) throw new Error(`slotted: ${base.name} has no prop "${key}"`);
  return defineComponent2({
    name: base.name,
    props: z2.object(shape),
    description: base.description,
    component: base.component
  });
}
function unionOf(components) {
  const refs = components.map((c) => c.ref);
  return refs.length === 1 ? refs[0] : z2.union(refs);
}
var shapes = [
  Box,
  Cyl,
  Sphere2,
  Torus,
  Plane2,
  Tube,
  Lathe,
  Extrude,
  Gear,
  Helix
];
var lazy = (list) => () => unionOf(list());
var sceneItems = lazy(() => [
  ...shapes,
  Group2,
  Repeat,
  Label,
  Arrow3D,
  Flow,
  Note,
  Badge
]);
var copyable = lazy(() => [...shapes, Group2]);
var paperItems = lazy(() => [
  Node,
  Arrow,
  Sketch,
  Badge,
  Note,
  Photo,
  Figure
]);
var Figure = slotted(Figure$1, { children: () => z2.array(sceneItems()) });
var Group2 = slotted(Group$1, { children: () => z2.array(sceneItems()) });
var Repeat = slotted(Repeat$1, { part: () => copyable() });
var Paper = slotted(Paper$1, { children: () => z2.array(paperItems()) });
var sceneComponents = [
  Figure,
  ...shapes,
  Group2,
  Repeat,
  Label,
  Arrow3D,
  Flow,
  Note,
  Badge,
  Paper,
  Node,
  Arrow,
  Sketch,
  Photo
];
var sceneGroups = [
  {
    name: "3D figure",
    components: ["Figure"]
  },
  {
    name: "Shapes",
    components: shapes.map((c) => c.name)
  },
  {
    name: "Assemblies",
    components: ["Group", "Repeat"]
  },
  {
    name: "Callouts and motion",
    components: [
      "Label",
      "Arrow3D",
      "Flow",
      "Note",
      "Badge"
    ]
  },
  {
    name: "Sketch diagrams and photos",
    components: [
      "Paper",
      "Node",
      "Arrow",
      "Sketch",
      "Photo"
    ]
  }
];
var sceneLibrary = createLibrary2({
  components: [...sceneComponents],
  componentGroups: sceneGroups,
  root: "Figure"
});
function itemsOf(items) {
  return (Array.isArray(items) ? items : []).filter((i) => !!i && typeof i === "object").filter((i) => i.value != null).map((i) => ({
    value: String(i.value),
    label: String(i.label ?? i.value),
    children: i.children ?? null
  }));
}
function boundField(props, ctx) {
  if (!isReactiveAssign(props.value)) return null;
  const { view } = ctx;
  return resolveStateField("tabs", props.value, view.store, view.evaluationContext, () => void 0, () => {
  });
}
function activeValue(inst, items, ctx) {
  const bound = boundField(inst.props, ctx);
  const wanted = bound ? bound.value : inst.local;
  return (items.find((i) => i.value === String(wanted ?? "")) ?? items[0])?.value;
}
function render$1(inst, ctx) {
  const items = itemsOf(inst.props.items);
  const active = activeValue(inst, items, ctx);
  const seen = /* @__PURE__ */ new Set();
  items.forEach((item, index) => {
    seen.add(item.value);
    let b = inst.buttons.get(item.value);
    if (!b) {
      b = document.createElement("button");
      b.type = "button";
      b.className = "oui3-tab oui3-interactive";
      b.setAttribute("role", "tab");
      const value = item.value;
      b.addEventListener("click", () => select$1(inst, ctx, value));
      inst.buttons.set(item.value, b);
    }
    if (b.textContent !== item.label) b.textContent = item.label;
    const on = item.value === active;
    b.classList.toggle("oui3-tab--active", on);
    b.setAttribute("aria-selected", on ? "true" : "false");
    b.disabled = ctx.view.isStreaming;
    if (inst.bar.children[index] !== b) inst.bar.insertBefore(b, inst.bar.children[index] ?? null);
  });
  for (const [value, b] of inst.buttons) if (!seen.has(value)) {
    b.remove();
    inst.buttons.delete(value);
  }
  const activeItem = items.find((i) => i.value === active);
  ctx.mountChildren(activeItem ? activeItem.children : null, {
    layer: "html",
    parent: inst.panel
  });
}
function select$1(inst, ctx, value) {
  if (ctx.view.isStreaming) return;
  const bound = boundField(inst.props, ctx);
  if (bound) {
    bound.setValue(value);
    return;
  }
  inst.local = value;
  render$1(inst, ctx);
}
function makeTabs(childUnion) {
  const union = typeof childUnion === "function" ? childUnion : () => childUnion;
  return defineComponent2({
    name: "Tabs",
    props: z2.object({
      items: z2.array(z2.object({
        value: z2.string(),
        label: z2.string(),
        get children() {
          return z2.array(union());
        }
      })),
      value: reactive(z2.string().optional())
    }),
    description: "Panels behind a row of tabs, only the active one shown; use it to switch between views such as outside/inside or specs/3D.",
    component: {
      kind: "html",
      updateAlways: true,
      create(_ctx, props) {
        const root = document.createElement("div");
        root.className = "oui3-tabs";
        const bar = document.createElement("div");
        bar.className = "oui3-tab-bar";
        bar.setAttribute("role", "tablist");
        const panel = document.createElement("div");
        panel.className = "oui3-tab-panel";
        panel.setAttribute("role", "tabpanel");
        root.append(bar, panel);
        return {
          root,
          bar,
          panel,
          local: !isReactiveAssign(props.value) && props.value != null ? String(props.value) : void 0,
          props,
          buttons: /* @__PURE__ */ new Map()
        };
      },
      update(inst, props, ctx) {
        inst.props = props;
        render$1(inst, ctx);
      },
      dispose() {
      },
      node: (inst) => inst.root
    }
  });
}
makeTabs(z2.any());
function createFormValidation() {
  let errors = {};
  const listeners = /* @__PURE__ */ new Set();
  return {
    validator: createFieldValidator({
      get: () => errors,
      update(next) {
        const value = typeof next === "function" ? next(errors) : next;
        if (value === errors) return;
        errors = value;
        for (const fn of [...listeners]) fn();
      }
    }),
    subscribe(fn) {
      listeners.add(fn);
      return () => void listeners.delete(fn);
    }
  };
}
var formsByStore = /* @__PURE__ */ new WeakMap();
function registerForm(store, name, form) {
  let forms = formsByStore.get(store);
  if (!forms) formsByStore.set(store, forms = /* @__PURE__ */ new Map());
  const map = forms;
  map.set(name, form);
  return () => {
    if (map.get(name) === form) map.delete(name);
  };
}
function findForm(ctx) {
  if (!ctx.formName) return void 0;
  return formsByStore.get(ctx.view.store)?.get(ctx.formName);
}
function bindField(ctx, props, el, componentType = "input") {
  let current = props;
  let validation = null;
  let localValidation = null;
  let unsubscribe = null;
  let registeredName = null;
  const message = el.ownerDocument.createElement("span");
  message.className = "oui3-field-error";
  message.setAttribute("role", "alert");
  message.hidden = true;
  el.after(message);
  const name = () => String(current.name ?? "");
  const rules = () => parseStructuredRules(current.rules);
  function field() {
    const { view, formName } = ctx;
    return resolveStateField(name(), current.value, view.store, view.evaluationContext, (fieldName) => view.getFieldValue(formName, fieldName), (fieldName, next) => view.setFieldValue(formName, componentType, fieldName, next));
  }
  function showMessage() {
    const error = validation?.validator.getFieldError(name());
    message.textContent = error ?? "";
    message.hidden = !error;
    el.classList.toggle("oui3-invalid", !!error);
    el.setAttribute("aria-invalid", error ? "true" : "false");
  }
  function onBlur() {
    const r = rules();
    if (r.length && validation && !ctx.view.isStreaming) validation.validator.validateField(name(), binding.read(), r);
  }
  function onFocus() {
    if (rules().length) validation?.validator.clearFieldError(name());
  }
  el.addEventListener("blur", onBlur);
  el.addEventListener("focus", onFocus);
  function unregister2() {
    if (registeredName !== null) validation?.validator.unregisterField(registeredName);
    registeredName = null;
  }
  const binding = {
    read: () => field().value,
    write(value) {
      if (ctx.view.isStreaming) return;
      field().setValue(value);
      if (rules().length) validation?.validator.clearFieldError(name());
    },
    sync(props2) {
      current = props2;
      const { view, formName } = ctx;
      el.disabled = view.isStreaming;
      if (!isReactiveAssign(props2.value) && name()) view.applyDefault({
        formName,
        componentType,
        name: name(),
        existingValue: view.getFieldValue(formName, name()),
        defaultValue: props2.value ?? void 0
      });
      const next = findForm(ctx) ?? (localValidation ??= createFormValidation());
      if (next !== validation) {
        unregister2();
        unsubscribe?.();
        validation = next;
        unsubscribe = next.subscribe(showMessage);
      }
      const r = rules();
      if (!view.isStreaming && r.length && name()) {
        if (registeredName !== null && registeredName !== name()) unregister2();
        validation.validator.registerField(name(), r, () => binding.read());
        registeredName = name();
      } else unregister2();
      showMessage();
    },
    dispose() {
      el.removeEventListener("blur", onBlur);
      el.removeEventListener("focus", onFocus);
      unregister2();
      unsubscribe?.();
      unsubscribe = null;
      message.remove();
    }
  };
  return binding;
}
function setControlValue(el, value) {
  if (el.value !== value) el.value = value;
}
var CopyToClipboard = defineAction({
  name: "CopyToClipboard",
  description: "Copies text to the clipboard",
  params: z2.object({ text: z2.string() })
});
var buttonProps = z2.object({
  label: z2.string(),
  action: action().optional(),
  variant: z2.enum(["primary", "secondary"]).optional(),
  share: z2.union([CopyToClipboard.ref, steps.OpenUrl.ref]).optional()
});
function needsValidation(plan) {
  const stepsOf = plan?.steps;
  if (!Array.isArray(stepsOf)) return true;
  return stepsOf.some((s) => s.type === ACTION_STEPS.ToAssistant || s.type === "custom_action" || s.type === ACTION_STEPS.Run && s.refType === "mutation");
}
function click(inst, ctx) {
  const { view, formName } = ctx;
  if (view.isStreaming) return;
  const { props } = inst;
  const form = findForm(ctx);
  const primary = props.variant !== "secondary";
  if (form && primary && needsValidation(props.action)) {
    if (!form.validator.validateForm()) return;
  }
  view.triggerAction(String(props.label ?? ""), formName, props.action);
}
function shareIcon(share) {
  return share?.steps?.[0]?.type === ACTION_STEPS.OpenUrl || share?.type === "open_url" ? {
    icon: "↗",
    title: "Open link"
  } : {
    icon: "⧉",
    title: "Copy"
  };
}
var Button = defineComponent2({
  name: "Button",
  props: buttonProps,
  description: "A clickable button that runs an action (default: sends its label to the assistant); share adds a small copy/open-link button.",
  component: {
    kind: "html",
    create(ctx, props) {
      const root = document.createElement("span");
      root.className = "oui3-button-group";
      const main = document.createElement("button");
      main.type = "button";
      main.className = "oui3-button oui3-interactive";
      const share = document.createElement("button");
      share.type = "button";
      share.className = "oui3-button oui3-button--icon oui3-button--secondary oui3-interactive";
      share.hidden = true;
      root.append(main, share);
      const inst = {
        root,
        main,
        share,
        props
      };
      main.addEventListener("click", () => click(inst, ctx));
      share.addEventListener("click", () => {
        if (ctx.view.isStreaming || !inst.props.share) return;
        ctx.view.triggerAction(String(inst.props.label ?? ""), ctx.formName, inst.props.share);
      });
      return inst;
    },
    update(inst, props, ctx) {
      inst.props = props;
      const label2 = props.label == null ? "" : String(props.label);
      if (inst.main.textContent !== label2) inst.main.textContent = label2;
      const secondary = props.variant === "secondary";
      inst.main.classList.toggle("oui3-button--secondary", secondary);
      inst.main.classList.toggle("oui3-button--primary", !secondary);
      const streaming = ctx.view.isStreaming;
      inst.main.disabled = streaming;
      inst.share.disabled = streaming;
      inst.share.hidden = !props.share;
      if (props.share) {
        const { icon, title } = shareIcon(props.share);
        inst.share.textContent = icon;
        inst.share.title = title;
        inst.share.setAttribute("aria-label", title);
      }
    },
    dispose() {
    },
    node: (inst) => inst.root
  }
});
var Card$1 = defineComponent2({
  name: "Card",
  props: z2.object({
    title: z2.string(),
    children: z2.array(z2.any()).optional()
  }),
  description: "A titled panel; use it to group a section's content under a heading.",
  component: {
    kind: "html",
    create() {
      const root = document.createElement("section");
      root.className = "oui3-card oui3-grid-paper";
      const title = document.createElement("h3");
      title.className = "oui3-card-title";
      const body = document.createElement("div");
      body.className = "oui3-card-body";
      root.append(title, body);
      return {
        root,
        title,
        body
      };
    },
    update(inst, props) {
      const text = props.title == null ? "" : String(props.title);
      if (inst.title.textContent !== text) inst.title.textContent = text;
      inst.title.hidden = !text;
    },
    dispose() {
    },
    node: (inst) => inst.root,
    childHost: (inst) => ({
      layer: "html",
      parent: inst.body
    })
  }
});
var Form$1 = defineComponent2({
  name: "Form",
  props: z2.object({
    name: z2.string(),
    children: z2.array(z2.any())
  }),
  description: "Groups inputs under a form name so a Button submits their values together, after validating their rules.",
  component: {
    kind: "html",
    create() {
      const el = document.createElement("form");
      el.className = "oui3-form";
      el.noValidate = true;
      el.addEventListener("submit", (e) => e.preventDefault());
      return {
        el,
        name: void 0,
        validation: createFormValidation(),
        unregister: null,
        registeredKey: null
      };
    },
    update(inst, props, ctx) {
      const name = props.name == null ? void 0 : String(props.name);
      inst.name = name;
      const store = ctx.view.store;
      const key = inst.registeredKey;
      if (!key || key[0] !== store || key[1] !== name) {
        inst.unregister?.();
        inst.unregister = null;
        inst.registeredKey = null;
        if (name) {
          inst.unregister = registerForm(store, name, inst.validation);
          inst.registeredKey = [store, name];
        }
      }
    },
    dispose(inst) {
      inst.unregister?.();
    },
    node: (inst) => inst.el,
    childHost: (inst) => ({
      layer: "html",
      parent: inst.el
    }),
    childContext: (inst) => ({ formName: inst.name })
  }
});
var rulesSchema = z2.object({
  required: z2.boolean().optional(),
  email: z2.boolean().optional(),
  url: z2.boolean().optional(),
  numeric: z2.boolean().optional(),
  min: z2.number().optional(),
  max: z2.number().optional(),
  minLength: z2.number().optional(),
  maxLength: z2.number().optional(),
  pattern: z2.string().optional()
}).optional();
var Input = defineComponent2({
  name: "Input",
  props: z2.object({
    name: z2.string(),
    placeholder: z2.string().optional(),
    value: reactive(z2.string().optional()),
    rules: rulesSchema
  }),
  description: "A one-line text field; bind value to a $variable for live use, or put it in a Form with rules to collect and validate input.",
  component: {
    kind: "html",
    updateAlways: true,
    create(ctx, props) {
      const root = document.createElement("div");
      root.className = "oui3-field oui3-input-field";
      const el = document.createElement("input");
      el.className = "oui3-input oui3-interactive";
      el.type = "text";
      root.appendChild(el);
      const field = bindField(ctx, props, el, "input");
      el.addEventListener("input", () => field.write(el.value));
      return {
        root,
        input: el,
        field
      };
    },
    update(inst, props) {
      const { input: el, field } = inst;
      field.sync(props);
      el.name = String(props.name ?? "");
      el.placeholder = props.placeholder == null ? "" : String(props.placeholder);
      const rules = props.rules ?? {};
      el.type = rules.email ? "email" : rules.url ? "url" : "text";
      el.required = !!rules.required;
      const value = field.read();
      setControlValue(el, value == null ? "" : String(value));
    },
    dispose(inst) {
      inst.field.dispose();
    },
    node: (inst) => inst.root
  }
});
var metricProps = z2.object({
  label: z2.string(),
  value: z2.number()
});
var formatter = new Intl.NumberFormat(void 0, { maximumFractionDigits: 2 });
function formatMetric(value) {
  const n = typeof value === "string" && value.trim() !== "" ? Number(value) : value;
  return typeof n === "number" && Number.isFinite(n) ? formatter.format(n) : "—";
}
var Metric = defineComponent2({
  name: "Metric",
  props: metricProps,
  description: "A labelled key number; use it for a single figure such as a total, a size or a count.",
  component: {
    kind: "html",
    create() {
      const root = document.createElement("div");
      root.className = "oui3-metric";
      const label2 = document.createElement("div");
      label2.className = "oui3-metric-label";
      const value = document.createElement("div");
      value.className = "oui3-metric-value";
      root.append(label2, value);
      return {
        root,
        label: label2,
        value
      };
    },
    update(inst, props) {
      const label2 = props.label == null ? "" : String(props.label);
      if (inst.label.textContent !== label2) inst.label.textContent = label2;
      const value = formatMetric(props.value);
      if (inst.value.textContent !== value) inst.value.textContent = value;
    },
    dispose() {
    },
    node: (inst) => inst.root
  }
});
var SelectItem = defineComponent2({
  name: "SelectItem",
  props: z2.object({
    value: z2.string(),
    label: z2.string()
  }),
  description: "One option of a Select: the stored value and the label shown.",
  component: {
    kind: "html",
    create() {
      const el = document.createElement("span");
      el.className = "oui3-select-item";
      return el;
    },
    update(el, props) {
      el.textContent = String(props.label ?? props.value ?? "");
    },
    dispose() {
    }
  }
});
var selectProps = z2.object({
  name: z2.string(),
  items: z2.array(SelectItem.ref),
  value: reactive(z2.string().optional())
});
function optionsOf(items) {
  return (Array.isArray(items) ? items : []).filter((i) => isElementNode(i) && i.typeName === "SelectItem").map((i) => {
    const p = i.props;
    const value = String(p.value ?? "");
    return {
      value,
      label: String(p.label ?? value)
    };
  });
}
var Select = defineComponent2({
  name: "Select",
  props: selectProps,
  description: "A dropdown of SelectItem options; bind value to a $variable, or put it in a Form to submit the choice.",
  component: {
    kind: "html",
    updateAlways: true,
    create(ctx, props) {
      const root = document.createElement("div");
      root.className = "oui3-field oui3-select-field";
      const el = document.createElement("select");
      el.className = "oui3-select oui3-interactive";
      const placeholder = document.createElement("option");
      placeholder.value = "";
      placeholder.textContent = "Choose…";
      placeholder.disabled = true;
      el.appendChild(placeholder);
      root.appendChild(el);
      const field = bindField(ctx, props, el, "select");
      el.addEventListener("change", () => field.write(el.value));
      return {
        root,
        select: el,
        placeholder,
        field,
        optionsKey: ""
      };
    },
    update(inst, props) {
      const { select: el, field } = inst;
      field.sync(props);
      el.name = String(props.name ?? "");
      const options = optionsOf(props.items);
      const key = JSON.stringify(options);
      if (key !== inst.optionsKey) {
        inst.optionsKey = key;
        while (el.options.length > 1) el.remove(1);
        for (const o of options) el.add(new Option(o.label, o.value));
      }
      const value = field.read();
      const text = value == null ? "" : String(value);
      setControlValue(el, options.some((o) => o.value === text) ? text : "");
    },
    dispose(inst) {
      inst.field.dispose();
    },
    node: (inst) => inst.root
  }
});
var sliderProps = z2.object({
  name: z2.string(),
  min: z2.number().optional(),
  max: z2.number().optional(),
  step: z2.number().optional(),
  value: reactive(z2.number().optional()),
  label: z2.string().optional()
});
function num(value, fallback) {
  const n = typeof value === "string" && value.trim() !== "" ? Number(value) : value;
  return typeof n === "number" && Number.isFinite(n) ? n : fallback;
}
var Slider = defineComponent2({
  name: "Slider",
  props: sliderProps,
  description: "A range slider for a number (min 0, max 1, step 0.01 by default); bind value to a $variable to drive a 3D prop such as explode.",
  component: {
    kind: "html",
    updateAlways: true,
    create(ctx, props) {
      const root = document.createElement("label");
      root.className = "oui3-field oui3-slider-field";
      const caption = document.createElement("span");
      caption.className = "oui3-field-label";
      const row = document.createElement("span");
      row.className = "oui3-slider-row";
      const el = document.createElement("input");
      el.type = "range";
      el.className = "oui3-slider oui3-interactive";
      const readout = document.createElement("span");
      readout.className = "oui3-slider-value";
      row.append(el, readout);
      root.append(caption, row);
      const field = bindField(ctx, props, el, "slider");
      el.addEventListener("input", () => field.write(Number(el.value)));
      return {
        root,
        caption,
        input: el,
        readout,
        field
      };
    },
    update(inst, props) {
      const { input: el, field } = inst;
      field.sync(props);
      let min = num(props.min, 0);
      let max = num(props.max, 1);
      if (max < min) [min, max] = [max, min];
      const step2 = num(props.step, 0.01);
      el.name = String(props.name ?? "");
      el.min = String(min);
      el.max = String(max);
      el.step = step2 > 0 ? String(step2) : "any";
      const label2 = props.label == null ? "" : String(props.label);
      inst.caption.textContent = label2;
      inst.caption.hidden = !label2;
      if (label2) el.setAttribute("aria-label", label2);
      const value = Math.min(max, Math.max(min, num(field.read(), min)));
      setControlValue(el, String(value));
      inst.readout.textContent = String(Math.round(value * 1e3) / 1e3);
    },
    dispose(inst) {
      inst.field.dispose();
    },
    node: (inst) => inst.root
  }
});
var Stack$1 = defineComponent2({
  name: "Stack",
  props: z2.object({
    children: z2.array(z2.any()),
    direction: z2.enum(["row", "column"]).optional()
  }),
  description: "Lays out children in a column (default) or a row; use it as the root and to group things side by side.",
  component: {
    kind: "html",
    create() {
      const el = document.createElement("div");
      el.className = "oui3-stack";
      return el;
    },
    update(el, props) {
      const row = props.direction === "row";
      el.classList.toggle("oui3-stack--row", row);
      el.classList.toggle("oui3-stack--column", !row);
    },
    dispose() {
    },
    childHost: (el) => ({
      layer: "html",
      parent: el
    })
  }
});
var Col = defineComponent2({
  name: "Col",
  props: z2.object({
    label: z2.string(),
    data: z2.array(z2.any()).optional()
  }),
  description: "One Table column: a header label and its cell values, top to bottom.",
  component: {
    kind: "html",
    create() {
      const el = document.createElement("span");
      el.className = "oui3-col";
      el.hidden = true;
      return el;
    },
    update() {
    },
    dispose() {
    }
  }
});
var tableProps = z2.object({ columns: z2.array(Col.ref) });
function cellValue(value) {
  if (value == null) return null;
  if (isElementNode(value) || typeof value === "string" || typeof value === "number") return value;
  if (Array.isArray(value) && value.every(isElementNode)) return value;
  if (typeof value === "boolean") return String(value);
  try {
    return JSON.stringify(value);
  } catch {
    return String(value);
  }
}
function colsOf(columns) {
  return (Array.isArray(columns) ? columns : []).filter((c) => isElementNode(c) && c.typeName === "Col");
}
function render(inst, props, ctx) {
  const cols = colsOf(props.columns);
  const data = cols.map((c) => Array.isArray(c.props.data) ? c.props.data : []);
  const rowCount = data.reduce((n, d) => Math.max(n, d.length), 0);
  while (inst.headRow.cells.length > cols.length) inst.headRow.deleteCell(-1);
  cols.forEach((c, i) => {
    const th = inst.headRow.cells[i] ?? inst.headRow.appendChild(document.createElement("th"));
    const label2 = c.props.label == null ? "" : String(c.props.label);
    if (th.textContent !== label2) th.textContent = label2;
  });
  const unmount = (td) => ctx.mountChildren(null, {
    layer: "html",
    parent: td
  });
  while (inst.cells.length > rowCount) {
    inst.cells.pop().forEach(unmount);
    inst.body.rows[inst.cells.length]?.remove();
  }
  for (let r = 0; r < rowCount; r++) {
    const tr = inst.body.rows[r] ?? inst.body.insertRow();
    const row = inst.cells[r] ??= [];
    while (row.length > cols.length) {
      unmount(row.pop());
      tr.deleteCell(-1);
    }
    for (let c = 0; c < cols.length; c++) {
      const td = row[c] ??= tr.insertCell();
      ctx.mountChildren(cellValue(data[c][r]), {
        layer: "html",
        parent: td
      });
    }
  }
}
var Table = defineComponent2({
  name: "Table",
  props: tableProps,
  description: "A table built from Col columns; use it for rows of comparable values.",
  component: {
    kind: "html",
    updateAlways: true,
    create() {
      const root = document.createElement("div");
      root.className = "oui3-table-wrap";
      const tableEl = document.createElement("table");
      tableEl.className = "oui3-table";
      const headRow = tableEl.createTHead().insertRow();
      const body = tableEl.createTBody();
      root.appendChild(tableEl);
      return {
        root,
        table: tableEl,
        headRow,
        body,
        cells: []
      };
    },
    update(inst, props, ctx) {
      render(inst, props, ctx);
    },
    dispose() {
    },
    node: (inst) => inst.root
  }
});
var tagProps = z2.object({
  text: z2.string(),
  color: z2.enum([
    "gray",
    "green",
    "red"
  ]).optional()
});
var COLORS = [
  "gray",
  "green",
  "red"
];
var Tag = defineComponent2({
  name: "Tag",
  props: tagProps,
  description: "A small coloured label for a status or category (gray, green or red).",
  component: {
    kind: "html",
    create() {
      const el = document.createElement("span");
      el.className = "oui3-tag";
      return el;
    },
    update(el, props) {
      const value = props.text == null ? "" : String(props.text);
      if (el.textContent !== value) el.textContent = value;
      const color = COLORS.includes(props.color) ? props.color : "gray";
      for (const c of COLORS) el.classList.toggle(`oui3-tag--${c}`, c === color);
    },
    dispose() {
    }
  }
});
var Text = defineComponent2({
  name: "Text",
  props: z2.object({
    text: z2.string(),
    variant: z2.enum(["body", "heading"]).optional()
  }),
  description: 'A run of text; use variant "heading" for a title and "body" (default) for prose.',
  component: {
    kind: "html",
    create() {
      const el = document.createElement("div");
      el.className = "oui3-text";
      return el;
    },
    update(el, props) {
      const value = props.text == null ? "" : String(props.text);
      if (el.textContent !== value) el.textContent = value;
      const heading = props.variant === "heading";
      el.classList.toggle("oui3-text--heading", heading);
      el.classList.toggle("oui3-text--body", !heading);
      if (heading) {
        el.setAttribute("role", "heading");
        el.setAttribute("aria-level", "2");
      } else {
        el.removeAttribute("role");
        el.removeAttribute("aria-level");
      }
    },
    dispose() {
    }
  }
});
var Toggle = defineComponent2({
  name: "Toggle",
  props: z2.object({
    name: z2.string(),
    label: z2.string(),
    value: reactive(z2.boolean().optional())
  }),
  description: "An on/off switch; bind value to a boolean $variable to show, hide or animate something.",
  component: {
    kind: "html",
    updateAlways: true,
    create(ctx, props) {
      const root = document.createElement("label");
      root.className = "oui3-field oui3-toggle";
      const el = document.createElement("input");
      el.type = "checkbox";
      el.setAttribute("role", "switch");
      el.className = "oui3-toggle-input oui3-interactive";
      const track = document.createElement("span");
      track.className = "oui3-toggle-track";
      track.setAttribute("aria-hidden", "true");
      const caption = document.createElement("span");
      caption.className = "oui3-field-label";
      root.append(el, track, caption);
      const field = bindField(ctx, props, el, "toggle");
      el.addEventListener("change", () => field.write(el.checked));
      return {
        root,
        input: el,
        caption,
        field
      };
    },
    update(inst, props) {
      const { input: el, field } = inst;
      field.sync(props);
      el.name = String(props.name ?? "");
      inst.caption.textContent = props.label == null ? "" : String(props.label);
      const on = field.read() === true || field.read() === "true";
      if (el.checked !== on) el.checked = on;
    },
    dispose(inst) {
      inst.field.dispose();
    },
    node: (inst) => inst.root
  }
});
var children = () => z2.array(uiChildUnion());
var Stack = slotted(Stack$1, { children });
var Card = slotted(Card$1, { children: () => children().optional() });
var Form = slotted(Form$1, { children });
var Tabs = makeTabs(() => uiChildUnion());
var uiContent = [
  Stack,
  Card,
  Text,
  Tag,
  Metric,
  Button,
  Form,
  Input,
  Select,
  SelectItem,
  Table,
  Col,
  Slider,
  Toggle,
  Tabs
];
function uiChildUnion() {
  return unionOf(uiContent);
}
var uiLibrary = createLibrary2({
  components: [...uiContent],
  componentGroups: [
    {
      name: "Layout",
      components: [
        "Stack",
        "Card",
        "Tabs"
      ]
    },
    {
      name: "Display",
      components: [
        "Text",
        "Tag",
        "Metric",
        "Table",
        "Col"
      ]
    },
    {
      name: "Forms and controls",
      components: [
        "Form",
        "Input",
        "Select",
        "SelectItem",
        "Slider",
        "Toggle",
        "Button"
      ]
    }
  ],
  actions: [CopyToClipboard],
  root: "Stack"
});
var contentSlots = [
  "Stack.children",
  "Card.children",
  "Form.children"
];
var slottedIn = [
  Figure,
  Paper,
  Photo,
  Note
];
var ThreeTabs = makeTabs(() => unionOf([...uiContent, ...slottedIn]));
var extended = uiLibrary.extend({ components: {
  add: sceneComponents.map((component) => slottedIn.includes(component) ? {
    component,
    slots: contentSlots
  } : component),
  override: [ThreeTabs]
} });
var threeGroups = [...sceneGroups, ...uiLibrary.componentGroups ?? []];
var threeLibrary = createLibrary2({
  components: Object.values(extended.components),
  componentGroups: threeGroups,
  actions: Object.values(extended.actions),
  functions: Object.values(extended.functions),
  root: extended.root
});
var scenePromptLibrary = threeLibrary.extend({ components: { remove: [
  "Card",
  "Tag",
  "Metric",
  "Form",
  "Input",
  "Select",
  "SelectItem",
  "Table",
  "Col",
  "Tabs",
  "Paper",
  "Node",
  "Arrow",
  "Sketch",
  "Photo"
] } });
var VERSION = "0.0.0";
export {
  Arrow,
  Arrow3D,
  Badge,
  Box,
  Button,
  Card,
  Col,
  CopyToClipboard,
  Cyl,
  Extrude,
  Figure,
  Flow,
  Form,
  Gear,
  Group2 as Group,
  Helix,
  Input,
  Label,
  Lathe,
  Metric,
  Node,
  Note,
  Paper,
  Photo,
  Plane2 as Plane,
  Repeat,
  Select,
  SelectItem,
  Sketch,
  Slider,
  Sphere2 as Sphere,
  Stack,
  Table,
  Tabs,
  Tag,
  Text,
  Toggle,
  Torus,
  Tube,
  VERSION,
  createLibrary2 as createLibrary,
  createNoopBackend,
  createRenderer,
  createWebGLBackend,
  defineComponent2 as defineComponent,
  fullPromptOptions,
  makeTabs,
  partOptionsSchema,
  promptOptions,
  sceneLibrary,
  scenePromptLibrary,
  slotted,
  threeLibrary,
  uiLibrary,
  vec2Schema,
  vec3Schema,
  wobble
};
