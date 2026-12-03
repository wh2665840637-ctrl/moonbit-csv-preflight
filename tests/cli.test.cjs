const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { mkdtempSync, rmdirSync, unlinkSync, writeFileSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join, resolve } = require('node:path');
const { test } = require('node:test');

const project = resolve(__dirname, '..');
const executable = process.env.PREFLIGHT_TEST_BIN
  ?? join(project, '_build', 'js', 'debug', 'build', 'cmd', 'main', 'main.js');

function run(...args) {
  const result = spawnSync(process.execPath, [executable, ...args], {
    cwd: project,
    encoding: 'utf8',
    timeout: 5000,
  });
  if (result.error) throw result.error;
  return {
    status: result.status,
    output: result.stdout.replaceAll('\r\n', '\n'),
    error: result.stderr.replaceAll('\r\n', '\n'),
  };
}

function withCsvPair(beforeText, afterText, check) {
  const directory = mkdtempSync(join(tmpdir(), 'csv preflight-'));
  const before = join(directory, 'before.csv');
  const after = join(directory, 'after.csv');
  const written = [];
  try {
    writeFileSync(before, beforeText, 'utf8');
    written.push(before);
    writeFileSync(after, afterText, 'utf8');
    written.push(after);
    check(before, after);
  } finally {
    for (const file of written) unlinkSync(file);
    rmdirSync(directory);
  }
}

test('the entry point handles help, version, and missing arguments', () => {
  assert.equal(run().status, 0);
  const help = run('--help');
  assert.equal(help.status, 0);
  assert.match(help.output, /--key/);
  assert.match(help.output, /--forbid-delete/);
  assert.match(help.output, /--json/);
  const version = run('--version');
  assert.equal(version.status, 0);
  assert.match(version.output, /^\d+\.\d+\.\d+/);
  assert.equal(run('before.csv').status, 2);
});

test('compares quoted CSV fields and reports added, removed and edited keys', () => {
  const before = 'sku,name,price\n001,"Folders, blue",8.50\n1,Notebook,12\n';
  const after = '\uFEFFsku,name,price\r\n001,"Folders, blue",9.00\r\n002,Ruler,3\r\n';
  withCsvPair(before, after, (oldPath, newPath) => {
    const result = run('--key', 'sku', oldPath, newPath);
    assert.equal(result.status, 0);
    assert.equal(result.output, [
      'Key: "sku"',
      'Summary: 1 added, 1 removed, 1 modified',
      'ADDED "002"',
      'REMOVED "1"',
      'MODIFIED "001"',
      '  "price": "8.50" -> "9.00"',
      '',
    ].join('\n'));
  });
});

test('uses id by default and ignores row and column reordering', () => {
  withCsvPair('id,name\n1,甲\n2,乙\n', 'name,id\n乙,2\n甲,1\n', (before, after) => {
    const result = run(before, after);
    assert.equal(result.status, 0);
    assert.match(result.output, /0 added, 0 removed, 0 modified/);
  });
});

test('reports actual source lines for empty keys and duplicates after multiline fields', () => {
  withCsvPair('id,name\n1,Sample\n', 'id,name\n ,Missing\n', (before, after) => {
    const result = run(before, after);
    assert.equal(result.status, 2);
    assert.match(result.error, /line 2 has an empty value/);
  });
  withCsvPair('id,name\n1,Sample\n', 'id,name\n1,"Line one\nLine two"\n1,Again\n', (before, after) => {
    const result = run(before, after);
    assert.equal(result.status, 2);
    assert.match(result.error, /line 4 duplicates 'id' value "1" from line 2/);
  });
});

test('rejects malformed files, missing keys, and mismatched schemas', () => {
  const cases = [
    ['id,name\n1,"broken\n', /quoted field is not closed/],
    ['sku,name\n1,Sample\n', /missing key column 'id'/],
    ['id,description\n1,Sample\n', /missing column "name"/],
    ['id,name,price\n1,Sample,0\n', /extra columns: "price"/],
  ];
  for (const [newCsv, message] of cases) {
    withCsvPair('id,name\n1,Sample\n', newCsv, (before, after) => {
      const result = run(before, after);
      assert.equal(result.status, 2);
      assert.match(result.error, message);
      assert.equal(result.output, '');
    });
  }
  withCsvPair('id,name\n1,Sample\n', 'id,name\n', (before, after) => {
    const result = run(`${before}.missing`, after);
    assert.equal(result.status, 2);
    assert.match(result.error, /cannot read/);
  });
});

test('returns status 3 for a disallowed deletion and still reports it', () => {
  withCsvPair('id,name\n1,Sample\n', 'id,name\n', (before, after) => {
    const allowed = run(before, after);
    assert.equal(allowed.status, 0);
    assert.match(allowed.output, /REMOVED "1"/);
    const blocked = run('--forbid-delete', before, after);
    assert.equal(blocked.status, 3);
    assert.match(blocked.output, /REMOVED "1"/);
    assert.match(blocked.output, /BLOCKED:/);
    assert.equal(run('--forbid-delete', after, before).status, 0);
  });
});

test('rejects invalid UTF-8 before comparing potentially corrupted values', () => {
  const invalid = Buffer.concat([Buffer.from('id,name\n1,'), Buffer.from([0xff])]);
  withCsvPair('id,name\n1,Sample\n', invalid, (before, after) => {
    const result = run(before, after);
    assert.equal(result.status, 2);
    assert.match(result.error, /invalid UTF-8/);
    assert.equal(result.output, '');
  });
});

test('preserves the entire redirected report when many deletions are blocked', () => {
  const count = 10000;
  const rows = Array.from({ length: count }, (_, index) => `item-${index},Sample`);
  withCsvPair(`id,name\n${rows.join('\n')}\n`, 'id,name\n', (before, after) => {
    const result = run('--forbid-delete', before, after);
    assert.equal(result.status, 3);
    assert.equal(result.error, '');
    assert.equal(result.output.match(/^REMOVED /gm)?.length, count);
    assert.match(result.output, /REMOVED "item-9999"\nBLOCKED:.*10000 record/);
  });
});

test('JSON output preserves multiline values and reports policy failure separately', () => {
  const before = 'id,name\n1,"First\nline"\n2,Remove Me\n';
  const after = 'id,name\n1,"First\nline with ""quotes"""\n3,New\n';
  withCsvPair(before, after, (oldPath, newPath) => {
    const result = run('--json', '--forbid-delete', oldPath, newPath);
    assert.equal(result.status, 3);
    assert.equal(result.error, '');
    assert.deepEqual(JSON.parse(result.output), {
      key: 'id',
      status: 'blocked',
      blocking_rule: 'forbid-delete',
      summary: { added: 1, removed: 1, modified: 1 },
      added: ['3'],
      removed: ['2'],
      modified: [{
        key: '1',
        changes: [{ column: 'name', before: 'First\nline', after: 'First\nline with "quotes"' }],
      }],
    });

    const allowed = run('--json', oldPath, newPath);
    assert.equal(allowed.status, 0);
    const report = JSON.parse(allowed.output);
    assert.equal(report.status, 'ok');
    assert.equal(report.blocking_rule, null);
  });
});
