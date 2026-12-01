import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";
import ts from "typescript";
test("an earlier peer message is displayed before advancing the temple read receipt", async () => {
  const source = readFileSync(
    new URL("../src/components/BookingChat.vue", import.meta.url),
    "utf8",
  )
    .match(/<script setup lang="ts">([\s\S]*?)<\/script>/)[1]
    .replace(/^import [^\n]*$/gm, "");
  const rows = [{ id: 100 }],
    after = [],
    read = [];
  const env = {
    defineProps: () => ({ id: "test" }),
    ref: (value) => ({ value }),
    nextTick: async () => {},
    onMounted: () => {},
    onUnmounted: () => {},
    crypto: { randomUUID: () => "follower" },
    document: { hasFocus: () => true, visibilityState: "visible" },
    innerHeight: 100,
    client: {
      get: async (path, opts) => {
        if (!opts) return { canChat: true };
        after.push(opts.params.afterId);
        return { list: rows.filter((r) => r.id > (opts.params.afterId ?? 0)) };
      },
      post: async (path, body) => {
        if (path.endsWith("/read")) {
          read.push(body.throughId);
          return;
        }
        const r = { id: 102 };
        rows.push(r);
        return r;
      },
    },
  };
  vm.runInNewContext(
    ts.transpile(source + "\nglobalThis.chat={sync,send,messages,area,draft}", {
      target: ts.ScriptTarget.ES2022,
    }),
    env,
  );
  const { chat } = env;
  chat.area.value = { getBoundingClientRect: () => ({ top: 0, bottom: 90 }) };
  await chat.sync(true);
  rows.push({ id: 101 });
  chat.draft.value = "response";
  await chat.send();
  assert.deepEqual(after, [undefined, 100]);
  assert.deepEqual(
    Array.from(chat.messages.value, (m) => m.id),
    [100, 101, 102],
  );
  assert.deepEqual(read, [100, 102]);
});
