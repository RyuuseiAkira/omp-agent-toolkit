import assert from 'node:assert/strict';
import { test } from 'node:test';
import load from '../shared/omp/extensions/caveman-retrieve.ts';

function loaded(engine) {
  let tool;
  const str = { describe: () => str };
  load({ zod: { object: s => s, string: () => str }, registerTool: t => { tool = t; }, exec: engine });
  return tool;
}

test('the proxy-recognized recovery tool is read-only and always visible', () => {
  const { name, loadMode, approval } = loaded();
  assert.deepEqual({ name, loadMode, approval }, { name: 'mcp__caveman__caveman_retrieve', loadMode: 'essential', approval: 'read' });
});

test('bare and wrapped handles recover the exact original text', async () => {
  const tool = loaded(async (cmd, args) => {
    assert.match(cmd, /caveman-engine(\.exe)?$/);
    assert.deepEqual(args, ['retrieve', 'ccr_0123abcd']);
    return { code: 0, stdout: 'full text\n', stderr: '' };
  });
  for (const recovery_handle of ['ccr_0123abcd', '<<ccr:ccr_0123abcd>>']) {
    assert.equal((await tool.execute('1', { recovery_handle })).content[0].text, 'full text\n');
  }
});

test('invalid input never reaches the engine and retrieval failures surface', async () => {
  const tool = loaded(async () => assert.fail('invalid handle reached the engine'));
  for (const recovery_handle of ['--help; rm', 'ccr_ff --help', 'ccr_']) {
    await assert.rejects(tool.execute('1', { recovery_handle }), /ccr_/);
  }
  const gone = loaded(async () => ({ code: 1, stdout: '', stderr: 'unknown handle' }));
  await assert.rejects(gone.execute('1', { recovery_handle: 'ccr_ff' }), /unknown handle/);
});
