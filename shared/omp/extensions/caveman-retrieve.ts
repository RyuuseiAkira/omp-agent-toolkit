import { homedir } from 'node:os';
import { join } from 'node:path';
import type { ExtensionAPI } from '@oh-my-pi/pi-coding-agent';

export default function cavemanRetrieve(pi: ExtensionAPI) {
  const z = pi.zod;
  const engine = join(homedir(), '.caveman', 'bin', process.platform === 'win32' ? 'caveman-engine.exe' : 'caveman-engine');
  pi.registerTool({
    name: 'mcp__caveman__caveman_retrieve',
    label: 'Caveman recovery',
    description: 'Recover the original text from a Caveman ccr_ handle.',
    parameters: z.object({ recovery_handle: z.string().describe('A ccr_ handle or its full <<ccr:…>> marker') }),
    loadMode: 'essential',
    approval: 'read',
    async execute(_id: string, { recovery_handle }: { recovery_handle: string }, signal?: AbortSignal) {
      const match = /^(?:<<ccr:(ccr_[A-Za-z0-9_]+)>>|(ccr_[A-Za-z0-9_]+))$/.exec(recovery_handle.trim());
      if (!match) throw new Error('Expected a ccr_ handle or <<ccr:ccr_…>> marker.');
      const { code, stdout, stderr } = await pi.exec(engine, ['retrieve', match[1] ?? match[2]], { signal, timeout: 15000 });
      if (code !== 0) throw new Error(stderr.trim() || `Caveman recovery failed (exit ${code}).`);
      return { content: [{ type: 'text', text: stdout }], details: null };
    },
  });
}
