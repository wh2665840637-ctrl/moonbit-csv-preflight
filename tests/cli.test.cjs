const assert = require('node:assert/strict');
const { execFile, spawnSync } = require('node:child_process');
const { mkdtempSync, readFileSync, readdirSync, rmSync, rmdirSync, unlinkSync, writeFileSync } = require('node:fs');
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

test('rejects whitespace-only headers in both comparison and patch modes', () => {
  withCsvPair('id," \t "\n1,A\n', 'id," \t "\n1,B\n', (base, patch) => {
    for (const args of [[base, patch], ['--audit', '--base', base, base, patch]]) {
      const result = run(...args);
      assert.equal(result.status, 2);
      assert.equal(result.output, '');
      assert.match(result.error, /before\.csv.*header column 2: blank name/);
    }
  });
});

test('keeps surrounding spaces in nonblank column names significant', () => {
  withCsvPair('id,name, name \n1,A,B\n', 'id, name \n1,C\n', (base, patch) => {
    const result = run('--base', base, base, patch);
    assert.equal(result.status, 0);
    assert.equal(result.output, '"id","name"," name "\n"1","A","C"\n');
  });
});

test('one row can have compatible, already applied and conflicting fields together', () => {
  withCsvPair('id,a,b,c\n1,A,B,C\n', 'id,a,b,c\n1,A,Y,other\n', (base, live) => {
    withCsvPair('id,a,b,c\n1,X,Y,Z\n', '', patch => {
      const result = run('--audit', '--base', base, live, patch);
      assert.equal(result.status, 3);
      const audit = JSON.parse(result.output);
      assert.deepEqual(audit.edits.map(edit => [edit.column, edit.decision]), [
        ['a', 'compatible'], ['b', 'already_applied'], ['c', 'conflict'],
      ]);
      assert.equal(audit.would_apply_cells, 0);
      const merge = run('--json', '--base', base, live, patch);
      assert.equal(merge.status, 3);
      assert.equal(JSON.parse(merge.output).csv, null);
    });
  });
});

test('the entry point handles help, version, and missing arguments', () => {
  assert.equal(run().status, 0);
  const help = run('--help');
  assert.equal(help.status, 0);
  assert.match(help.output, /--key/);
  assert.match(help.output, /--forbid-delete/);
  assert.match(help.output, /--json/);
  assert.match(help.output, /--output/);
  assert.match(help.output, /--audit/);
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

function patchExample(name, ...options) {
  const prefix = `examples/patch/${name}`;
  return run('--base', `${prefix}-base.csv`, ...options,
    `${prefix}-current.csv`, `${prefix}-update.csv`);
}

test('merges edited columns and retains live order, stock, other rows, and empty cells', () => {
  const result = patchExample('products', '--key', 'sku');
  assert.deepEqual(result, {
    status: 0,
    error: '',
    output: [
      '"stock","sku","note","name","price"',
      '"40","002","Keep","Notebook","4.00"',
      '"27","001","","Folders, blue","13.00"',
      '"16","003","New","Ruler","2.50"',
      '',
    ].join('\n'),
  });
  const jsonResult = patchExample('products', '--key', 'sku', '--json');
  assert.equal(jsonResult.status, 0);
  assert.deepEqual(JSON.parse(jsonResult.output), {
    applied_cells: 2, already_applied_cells: 0, conflicts: [], csv: result.output,
  });
});

test('one conflicting cell blocks the entire roster patch and reports all three values', () => {
  const result = patchExample('roster', '--json');
  assert.equal(result.status, 3);
  assert.deepEqual(JSON.parse(result.output), {
    applied_cells: 0, already_applied_cells: 0, csv: null,
    conflicts: [{
      code: 'concurrent_edit', key: 'R002', patch_line: 3,
      column: 'group', base: 'B', current: 'D', proposed: 'C',
    }],
  });
  const plain = patchExample('roster');
  assert.equal(plain.status, 3);
  assert.equal(plain.output, '');
  assert.match(plain.error, /concurrent_edit/);
});

test('patches cannot recreate missing or unknown records and report already applied edits', () => {
  const result = patchExample('inventory', '--json');
  assert.equal(result.status, 3);
  const report = JSON.parse(result.output);
  assert.equal(report.csv, null);
  assert.equal(report.already_applied_cells, 1);
  assert.deepEqual(report.conflicts.map(({ code, key, patch_line }) => [code, key, patch_line]), [
    ['key_missing_from_current', 'WH-02', 3],
    ['key_not_in_base', 'WH-99', 4],
  ]);
});

test('reapplying a successful patch preserves other edits and writes no new changes', () => {
  const first = patchExample('products', '--key', 'sku');
  assert.equal(first.status, 0);
  withCsvPair(first.output, '', (merged) => {
    const rerun = run('--base', 'examples/patch/products-base.csv', '--key', 'sku',
      '--json', merged, 'examples/patch/products-update.csv');
    assert.equal(rerun.status, 0);
    assert.deepEqual(JSON.parse(rerun.output), {
      applied_cells: 0, already_applied_cells: 2, conflicts: [], csv: first.output,
    });
  });
});

test('unchanged submitted values preserve live edits and normalize quoted newlines to LF', () => {
  const base = 'id,note,clear\r\n1,"old\r\nline",x\r\n';
  withCsvPair(base, 'id,note,clear\r\n1,"live\r\nline ""quotes""",x\r\n', (baseline, live) => {
    withCsvPair('id,note,clear\r\n1,"old\r\nline",\r\n', '', (patch) => {
      const result = run('--base', baseline, '--json', live, patch);
      assert.equal(result.status, 0);
      assert.equal(result.error, '');
      const report = JSON.parse(result.output);
      assert.equal(report.applied_cells, 1);
      assert.equal(report.csv, '"id","note","clear"\n"1","live\nline ""quotes""",""\n');
    });
  });
});

test('rejects invalid patch schemas and incompatible switches without producing CSV', () => {
  const base = 'id,value\n1,old\n';
  withCsvPair(base, base, (baseline, live) => {
    for (const [patchText, diagnostic] of [
      ['id\n1\n', /at least one editable column/],
      ['id,typo\n1,new\n', /unknown column "typo"/],
      ['id,value\n1,new\n1,other\n', /duplicates/],
    ]) {
      withCsvPair(patchText, '', (patch) => {
        const result = run('--base', baseline, live, patch);
        assert.equal(result.status, 2);
        assert.equal(result.output, '');
        assert.match(result.error, diagnostic);
      });
    }
    withCsvPair('id,value\n', 'id,value,extra\n1,old,\n', (patch, wrongSchema) => {
      assert.equal(run('--base', baseline, live, patch).status, 0);
      const wrong = run('--base', baseline, wrongSchema, patch);
      assert.equal(wrong.status, 2);
      assert.match(wrong.error, /current CSV has extra columns/);
      const mixed = run('--base', baseline, '--forbid-delete', live, patch);
      assert.equal(mixed.status, 2);
      assert.match(mixed.error, /applies to snapshot comparison only/);
    });
  });
});

test('saves the merged CSV as UTF-8 at an output path with spaces', () => {
  withCsvPair('id,name\n001,更新前\n', 'id,name\n001,更新后\n', (baseline, patch) => {
    const directory = mkdtempSync(join(tmpdir(), 'csv preflight output-'));
    const output = join(directory, '合并 结果.csv');
    try {
      const result = run('--base', baseline, '--output', output, '--json', baseline, patch);
      assert.equal(result.status, 0);
      assert.equal(result.error, '');
      const report = JSON.parse(result.output);
      const expected = '"id","name"\n"001","更新后"\n';
      assert.equal(report.csv, expected);
      assert.deepEqual(readFileSync(output), Buffer.from(expected, 'utf8'));
      assert.deepEqual(readdirSync(directory), ['合并 结果.csv']);
    } finally {
      rmSync(output, { force: true });
      rmdirSync(directory);
    }
  });
});

test('refuses to replace an existing destination, including an input file', () => {
  const initial = 'id,name\n1,Original\n';
  withCsvPair(initial, 'id,name\n1,Proposed\n', (baseline, patch) => {
    const result = run('--base', baseline, '--output', baseline, baseline, patch);
    assert.equal(result.status, 2);
    assert.equal(result.output, '');
    assert.match(result.error, /destination already exists/);
    assert.equal(readFileSync(baseline, 'utf8'), initial);
    assert.deepEqual(readdirSync(resolve(baseline, '..')).sort(), ['after.csv', 'before.csv']);
    const noBase = run('--output', baseline, baseline, patch);
    assert.equal(noBase.status, 2);
    assert.match(noBase.error, /--output requires --base/);
  });
});

test('two writers competing for one destination publish only the winning CSV', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'csv preflight race-'));
  const base = join(dir, 'base.csv');
  const output = join(dir, 'merged.csv');
  const values = ['first', 'second'];
  const patches = values.map(value => join(dir, value + '.csv'));
  try {
    writeFileSync(base, 'id,name\n1,old\n');
    patches.forEach((path, i) => writeFileSync(path, 'id,name\n1,' + values[i] + '\n'));
    const results = await Promise.all(patches.map(patch => new Promise(resolveRun => {
      execFile(process.execPath, [executable, '--base', base, '--output', output, base, patch],
        { cwd: project, timeout: 10000 }, (error, stdout, stderr) => {
          resolveRun({ status: error ? error.code : 0, stdout, stderr });
        });
    })));
    assert.deepEqual(results.map(r => r.status).sort(), [0, 2]);
    const winner = results.findIndex(r => r.status === 0);
    const loser = results[1 - winner];
    assert.equal(results[winner].stderr, '');
    assert.match(loser.stderr, /destination already exists/);
    assert.equal(loser.stdout, '');
    assert.equal(readFileSync(output, 'utf8'), '"id","name"\n"1","' + values[winner] + '"\n');
    assert.deepEqual(readdirSync(dir).sort(), ['base.csv', 'first.csv', 'merged.csv', 'second.csv']);
  } finally {
    for (const path of [base, output, ...patches]) rmSync(path, { force: true });
    rmdirSync(dir);
  }
});

test('a missing output directory fails without printing the merged CSV', () => {
  const dir = mkdtempSync(join(tmpdir(), 'csv preflight missing-'));
  try {
    const result = patchExample('products', '--key', 'sku', '--json', '--output',
      join(dir, 'missing', 'merged.csv'));
    assert.equal(result.status, 2);
    assert.match(result.error, /cannot save CSV/);
    assert.equal(result.output, '');
    assert.deepEqual(readdirSync(dir), []);
  } finally {
    rmdirSync(dir);
  }
});

test('does not create an output file when any patch conflict blocks the batch', () => {
  const directory = mkdtempSync(join(tmpdir(), 'csv preflight conflict-'));
  try {
    const result = patchExample('roster', '--json', '--output', join(directory, 'merged.csv'));
    assert.equal(result.status, 3);
    assert.equal(JSON.parse(result.output).csv, null);
    assert.deepEqual(readdirSync(directory), []);
  } finally {
    rmdirSync(directory);
  }
});

test('audits a ready batch with only edited values and physical lines in all three files', () => {
  const base = 'id,name,note\n1,"Internal\nname",old\n2,Hidden,first\n';
  const live = 'note,id,name\nlast,2,"Other\nname"\nold,1,current\n';
  const changes = 'note,id\nlast,2\nnew,1\n';
  withCsvPair(base, live, (baseline, current) => {
    withCsvPair(changes, '', (patch) => {
      const result = run('--audit', '--base', baseline, current, patch);
      assert.equal(result.status, 0);
      assert.equal(result.error, '');
      assert.deepEqual(JSON.parse(result.output), {
        status: 'ready',
        compatible_cells: 1,
        would_apply_cells: 1,
        already_applied_cells: 1,
        conflicts: [],
        edits: [
          {
            key: '1', column: 'note', baseline_line: 2, current_line: 4, patch_line: 3,
            base: 'old', current: 'old', proposed: 'new', decision: 'compatible',
          },
          {
            key: '2', column: 'note', baseline_line: 4, current_line: 2, patch_line: 2,
            base: 'first', current: 'last', proposed: 'last', decision: 'already_applied',
          },
        ],
      });
      assert.doesNotMatch(result.output, /Internal|Hidden|Other/);
    });
  });
});

test('a blocked audit lists compatible and conflicting fields with zero pending writes', () => {
  const result = patchExample('roster', '--audit');
  assert.equal(result.status, 3);
  assert.equal(result.error, '');
  const audit = JSON.parse(result.output);
  assert.equal(audit.status, 'blocked');
  assert.equal(audit.compatible_cells, 1);
  assert.equal(audit.would_apply_cells, 0);
  assert.equal(audit.already_applied_cells, 0);
  assert.equal(Object.hasOwn(audit, 'csv'), false);
  assert.deepEqual(audit.edits.map(({ key, decision }) => [key, decision]), [
    ['R001', 'compatible'],
    ['R002', 'conflict'],
  ]);
  assert.deepEqual(audit.conflicts.map(({ key, code }) => [key, code]), [
    ['R002', 'concurrent_edit'],
  ]);

  const missing = patchExample('inventory', '--audit');
  assert.equal(missing.status, 3);
  const inventory = JSON.parse(missing.output);
  assert.equal(inventory.already_applied_cells, 1);
  assert.deepEqual(inventory.conflicts.map(({ key, code }) => [key, code]), [
    ['WH-02', 'key_missing_from_current'],
    ['WH-99', 'key_not_in_base'],
  ]);
});

test('audit requires a baseline and rejects file writes before touching the destination', () => {
  const directory = mkdtempSync(join(tmpdir(), 'csv preflight audit-'));
  try {
    const noBase = run('--audit', 'current.csv', 'patch.csv');
    assert.equal(noBase.status, 2);
    assert.match(noBase.error, /--audit requires --base/);
    const result = patchExample('roster', '--audit', '--output', join(directory, 'merged.csv'));
    assert.equal(result.status, 2);
    assert.equal(result.output, '');
    assert.match(result.error, /--audit cannot be used with --output/);
    assert.deepEqual(readdirSync(directory), []);
  } finally {
    rmdirSync(directory);
  }
});

function withTwoPatches(base, current, first, second, check) {
  const dir = mkdtempSync(join(tmpdir(), 'preflight-joint-'));
  try {
    const paths = [base, current, first, second].map((csv, i) => {
      const path = join(dir, i + '.csv');
      writeFileSync(path, csv);
      return path;
    });
    const [baseline, live, a, b] = paths;
    const merge = (swap, ...opts) => run('--base', baseline, '--co-patch',
      swap ? a : b, ...opts, live, swap ? b : a);
    check(merge, join(dir, 'new.csv'));
    paths.forEach((path, i) => assert.equal(readFileSync(path, 'utf8'), [base, current, first, second][i]));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test('joint import deduplicates identical edits, preserves live order and is symmetric', () => {
  withTwoPatches('id,x,y,z\n01,a,b,c\n', 'z,y,id,x\nlive,b,01,a\n',
    'id,x\n01,p\n', 'y,x,id\n"",p,01\n', (merge, out) => {
      const csv = '"z","y","id","x"\n"live","","01","p"\n';
      for (const swap of [true, false]) {
        const r = merge(swap, '--json');
        assert.equal(r.status, 0, r.error);
        assert.deepEqual(JSON.parse(r.output), { csv, conflicts: [], applied_cells: 2, already_applied_cells: 0 });
      }
      assert.equal(merge(false, '--output', out).status, 0);
      assert.equal(merge(true, '--output', out).status, 2);
      assert.equal(readFileSync(out, 'utf8'), csv);
    });
});

test('joint disagreement blocks both orders even when one proposal is already live', () => {
  withTwoPatches('id,x,y\n1,a,b\n', 'id,x,y\n1,p,b\n',
    'id,x\n1,p\n', 'id,x,y\n1,q,z\n', (merge, out) => {
      for (const swap of [true, false]) {
        const r = merge(swap, '--json', '--output', out);
        assert.equal(r.status, 3);
        const report = JSON.parse(r.output);
        assert.equal(report.csv, null);
        assert.equal(report.applied_cells, 0);
        assert.equal(report.audit.would_apply_cells, 0);
        const x = report.audit.cells.find(c => c.column === 'x');
        assert.equal(x.decision, 'patch_disagreement');
        assert.deepEqual([x.first,x.second], swap ? ['q','p'] : ['p','q']);
        assert.equal(x.first_line, 2);
        assert.equal(x.second_line, 2);
        assert.equal(readdirSync(resolve(out, '..')).length, 4);
      }
    });
});

test('joint audit localizes multiline fields and distinguishes absent rows by source', () => {
  withTwoPatches('id,x\n1,a\n2,b\n', 'id,x\n1,a\n',
    'id,x\n1,"a\nb"\n2,c\n', 'id,x\n3,z\n', (merge) => {
      const r = merge(false, '--audit');
      assert.equal(r.status, 3);
      const a = JSON.parse(r.output);
      assert.equal(a.cells[0].first, 'a\nb');
      assert.equal(a.first_conflicts[0].patch_line, 4);
      assert.equal(a.first_conflicts[0].code, 'key_missing_from_current');
      assert.equal(a.second_conflicts[0].code, 'key_not_in_base');
      assert.equal(a.would_apply_cells, 0);
      assert.equal(Object.hasOwn(a, 'csv'), false);
    });
});

test('joint patches ignore unchanged fields and count a repeated live edit once', () => {
  withTwoPatches('id,x,y\n1,a,b\n', 'id,x,y\n1,p,b\n',
    'id,x,y\n1,p,b\n', 'id,x,y\n1,p,q\n', (merge) => {
      const r = merge(false, '--audit');
      assert.equal(r.status, 0);
      const a = JSON.parse(r.output);
      assert.equal(a.already_applied_cells, 1);
      assert.equal(a.would_apply_cells, 1);
      assert.equal(a.cells.length, 2);
      assert.equal(a.cells.find(c => c.column === 'y').second, 'q');
    });
});

test('joint CLI rejects a missing baseline, duplicate switches and invalid second schema', () => {
  assert.equal(run('--co-patch','other.csv','live.csv','patch.csv').status, 2);
  assert.equal(run('--base','a','--co-patch','b','--co-patch','c','d','e').status, 2);
  withTwoPatches('id,x\n1,a\n','id,x\n1,a\n','id,x\n1,p\n','id,bad\n1,x\n',(merge) => {
    const r = merge(false, '--json');
    assert.equal(r.status, 2);
    assert.match(r.error, /unknown column/);
    assert.equal(r.output,'');
  });
});

test('joint roster examples distinguish agreement from conflict without touching exports', () => {
  for (const [variant, status, exit, cells] of [['agree','ready',0,3],['disagree','blocked',3,0]]) {
    const args = ['--base', 'examples/patch/roster-base.csv', '--co-patch',
      'examples/patch/roster-' + variant + '.csv', 'examples/patch/roster-base.csv', 'examples/patch/roster-update.csv'];
    const r = run('--audit', ...args);
    assert.equal(r.status, exit, r.error);
    const report = JSON.parse(r.output);
    assert.equal(report.status, status);
    assert.equal(report.would_apply_cells, cells);
    const group = report.cells.find(c => c.key === 'R002' && c.column === 'group');
    assert.deepEqual([group.first_line, group.second_line], [3,2]);
    const merged = run(...args);
    assert.equal(merged.status, exit);
    if (exit === 3) {
      assert.equal(merged.output, '');
      assert.match(merged.error, /patch_disagreement/);
    } else {
      assert.equal(merged.output, '"id","group","note"\n"R001","B","Confirmed"\n"R002","C","Reviewed"\n');
    }
  }
});

test('joint patches respect custom keys and never overwrite a third live value', () => {
  withTwoPatches('sku,x\n001,a\n','sku,x\n001,d\n','sku,x\n001,b\n','sku,x\n001,b\n',(merge) => {
    const r = merge(false,'--audit','--key','sku');
    assert.equal(r.status, 3);
    const a = JSON.parse(r.output);
    assert.equal(a.cells[0].decision, 'conflict');
    assert.equal(a.cells[0].key, '001');
    assert.equal(a.first_conflicts[0].code, 'concurrent_edit');
    assert.equal(a.second_conflicts[0].code, 'concurrent_edit');
    assert.equal(a.would_apply_cells, 0);
  });
});
