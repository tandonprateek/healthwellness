#!/usr/bin/env node
const fs = require('fs');
const path = require('path');

const repoRoot = path.resolve(__dirname, '..', '..');
const classesDir = path.join(repoRoot, 'force-app', 'main', 'default', 'classes');
const flowsDir = path.join(repoRoot, 'force-app', 'main', 'default', 'flows');
const outPlan = path.join(__dirname, 'flow-test-plan.md');

function readTemplate(name) {
    return fs.readFileSync(path.join(__dirname, 'templates', name), 'utf8');
}

function parseApex(fileContent) {
    const classMatch = fileContent.match(/\b(public|global|private)\s+(?:with\s+sharing\s+)?class\s+([A-Za-z0-9_]+)/i);
    const className = classMatch ? classMatch[2] : null;

    // Find invocable methods
    const invocableRegex = /@InvocableMethod[\s\S]*?\n\s*public\s+static\s+void\s+([A-Za-z0-9_]+)\s*\(([^)]*)\)/gi;
    let invocables = [];
    let m;
    while ((m = invocableRegex.exec(fileContent)) !== null) {
        invocables.push({ name: m[1], params: m[2].trim() });
    }

    // Find public static methods (simple heuristic)
    const staticRegex = /public\s+static\s+[A-Za-z0-9_<, >]+\s+([A-Za-z0-9_]+)\s*\(/gi;
    let statics = [];
    while ((m = staticRegex.exec(fileContent)) !== null) {
        statics.push(m[1]);
    }

    return { className, invocables, statics };
}

function generateTestSkeleton(className, parsed) {
    const tpl = readTemplate('apexTest.template');
    // Try to create a sensible call example
    let callExample = '// e.g. ' + (parsed.invocables.length ? `${parsed.className}.${parsed.invocables[0].name}(new List<Id>{})` : `new ${parsed.className}();`);
    return tpl.replace(/{{CLASSNAME}}/g, className)
              .replace(/{{CALL_EXAMPLE}}/g, callExample);
}

function ensureDirExists(dir) {
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
}

function scanClasses() {
    if (!fs.existsSync(classesDir)) {
        console.error('Classes directory not found:', classesDir);
        process.exit(1);
    }

    const files = fs.readdirSync(classesDir).filter(f => f.endsWith('.cls'));
    const created = [];

    for (const f of files) {
        const full = path.join(classesDir, f);
        const content = fs.readFileSync(full, 'utf8');
        const parsed = parseApex(content);
        if (!parsed.className) continue;
        const testName = parsed.className + 'Test.cls';
        const testFull = path.join(classesDir, testName);
        if (fs.existsSync(testFull)) continue; // don't overwrite
        const skeleton = generateTestSkeleton(parsed.className, parsed);
        fs.writeFileSync(testFull, skeleton, 'utf8');
        created.push(testFull);
    }
    return created;
}

function scanFlows() {
    const plan = [];
    if (!fs.existsSync(flowsDir)) return plan;
    const files = fs.readdirSync(flowsDir).filter(f => f.endsWith('.flow-meta.xml'));
    for (const f of files) {
        const content = fs.readFileSync(path.join(flowsDir, f), 'utf8');
        // basic heuristics
        const labelMatch = content.match(/<label>([^<]+)<\/label>/);
        const triggerType = content.match(/<triggerType>([^<]+)<\/triggerType>/);
        plan.push({ file: f, label: labelMatch ? labelMatch[1] : f, trigger: triggerType ? triggerType[1] : 'Unknown' });
    }
    // write a simple markdown plan
    const md = ['# Flow Test Plan', '', 'Generated flow list and suggested tests', ''];
    for (const p of plan) {
        md.push(`## ${p.label}`);
        md.push(`- File: ${p.file}`);
        md.push(`- Trigger: ${p.trigger}`);
        md.push('- Suggested tests:');
        md.push('  - Validate flow runs on expected trigger');
        md.push('  - For Scheduled flows: ensure the schedule exists and performs expected queries');
        md.push('  - For each action call (Apex): add assertions that Apex action enqueued or updated records');
        md.push('');
    }
    fs.writeFileSync(outPlan, md.join('\n'), 'utf8');
    return plan;
}

function main() {
    const cmd = process.argv[2] || 'scan';
    if (cmd === 'scan') {
        console.log('Scanning Apex classes and generating test skeletons...');
        const created = scanClasses();
        console.log(`Created ${created.length} test skeleton(s).`);
        const flows = scanFlows();
        console.log(`Detected ${flows.length} flows and wrote flow-test-plan.md`);
        console.log('Done. Open tools/qa-agent/flow-test-plan.md and the generated *Test.cls files to fill in test data and assertions.');
    } else {
        console.log('Usage: node index.js scan');
    }
}

if (require.main === module) main();
