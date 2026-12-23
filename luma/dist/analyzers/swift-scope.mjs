// Structural hints over comment- and string-masked Swift. No device or compiler claims.
// Bound each modifier to its own expression and each computed property to its declaring type.
const identifier = "[A-Za-z_][A-Za-z0-9_]*";
const typeStart = /\b(?:struct|class|actor|extension|enum)\s+[A-Za-z_]\w*[^{};]*$/u;

function next(code, cursor) {
  while (cursor < code.length && /\s/u.test(code[cursor])) cursor++;
  return cursor;
}

function scopes(code) {
  const end = new Map(), types = [], stack = [];
  for (const token of code.matchAll(/[{}()[\]]/gu)) {
    const pos = token.index;
    if ("{([".includes(token[0])) {
      const type = token[0] === "{" && typeStart.test(code.slice(Math.max(0,pos-320),pos));
      stack.push({pos, type});
    } else {
      const start = stack.pop();
      if (!start) continue;
      end.set(start.pos, pos);
      if (start.type) types.push([start.pos,pos]);
    }
  }
  const owner = i => types.find(([a,b]) => a<i && b>i)?.[0] ?? -1;
  return {end,owner};
}

function modifierNames(code, start, end) {
  const list = new Set();
  let i = next(code,start);
  while (code[i] === ".") {
    const m = /^\.([A-Za-z_]\w*)\s*/u.exec(code.slice(i,i+150));
    if (!m) break;
    i += m[0].length;
    if (!end.has(i)) break;
    if (code[i] === "(" && code.slice(i+1,end.get(i)).trim().length>0) list.add(m[1]);
    i = next(code,end.get(i)+1);
    if (code[i] === "{" && end.has(i)) i = next(code,end.get(i)+1);
  }
  return list;
}

function missingButtonNames(code, end) {
  const missing = [];
  for (const m of code.matchAll(/\bButton\s*(?=[({])/gu)) {
    let cursor = m.index + m[0].length;
    let explicitAction = false;
    if (code[cursor] === "(" && end.has(cursor)) {
      explicitAction = /\baction\s*:/u.test(code.slice(cursor+1, end.get(cursor)));
      cursor = next(code,end.get(cursor)+1);
    }
    if (code[cursor] !== "{" || !end.has(cursor)) continue;
    const after = next(code,end.get(cursor)+1);
    const marker = /^label\s*:\s*/u.exec(code.slice(after,after+60));
    if (marker) cursor = after + marker[0].length;
    else if (!explicitAction) continue;
    if (code[cursor] !== "{" || !end.has(cursor)) continue;
    const label = code.slice(cursor+1,end.get(cursor));
    if (!/\bImage\s*\(/u.test(label) || /\b(?:Text|Label)\s*\(|\.accessibilityLabel\s*\(/u.test(label)) continue;
    if (!modifierNames(code,end.get(cursor)+1,end).has("accessibilityLabel")) missing.push(m.index);
  }
  return missing;
}

export function swiftScopeHints(code) {
  const {end,owner} = scopes(code);
  const guarded = new Set();
  const property = /\bvar\s+([A-Za-z_]\w*)\s*:\s*(?:SwiftUI\.)?Animation\s*\?\s*\{/gu;
  for (const m of code.matchAll(property)) {
    const start = m.index + m[0].length - 1;
    if (!end.has(start)) continue;
    const body = code.slice(start+1,end.get(start));
    const earlyExit = /\bguard\s+[^{};]{0,240}!\s*(?:self\.)?(?:reduceMotion|isReduceMotionEnabled)\b[^{};]{0,60}\belse\s*\{\s*return\s+nil\b/u;
    const alternative = /\b(?:reduceMotion|isReduceMotionEnabled)\s*\?\s*nil\s*:|\bif\s+(?:self\.)?(?:reduceMotion|isReduceMotionEnabled)\s*\{\s*return\s+nil\b/u;
    if (earlyExit.test(body) || alternative.test(body)) guarded.add(owner(start)+":"+m[1]);
  }
  const arg = new RegExp("^(?:\\.animation|withAnimation)\\s*\\(\\s*(?:self\\.)?("+identifier+")\\s*[,)]","u");
  return {
    missingNames: missingButtonNames(code,end),
    motionIsGuarded(index) {
      const m = arg.exec(code.slice(index,index+250));
      return Boolean(m && guarded.has(owner(index)+":"+m[1]));
    },
  };
}

export function blockingCall(code) {
  const calls = /\b(?:Data|String)\s*\(\s*contentsOf\s*:|Thread\s*\.\s*sleep\b|\bsleep\s*\(|\.wait\s*\(\s*\)|dispatch_sync\s*\(/gu;
  for (const call of code.matchAll(calls)) {
    if (call[0].startsWith("sleep") &&
      /\bawait\s+(?:_Concurrency\.)?Task(?:\s*<[^>{}]{1,100}>)?\s*\.\s*$/u.test(code.slice(Math.max(0,call.index-190),call.index))) continue;
    return call;
  }
  return null;
}
