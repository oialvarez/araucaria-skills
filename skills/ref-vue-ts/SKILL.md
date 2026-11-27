---
name: ref-vue-ts
description: >-
  Vue and TypeScript frontend standards: strict typing without any, readonly DI,
  symmetric onUnmounted listener and modal cleanup, store/API layering, WCAG AA
  accessibility, lazy loading, and surgical formatting hygiene. Load as a technical
  reference when working on Vue/TypeScript frontends.
---

# Reference Cartridge: Vue & TypeScript

> **Repository Convention Precedence**: When the active repository has a `CLAUDE.md` or `AGENTS.md` (e.g. `src/main/webapp/CLAUDE.md`), its framework version (such as Vue 2.6 Class Components `@Component` + Vuex 3 vs Vue 3 `<script setup lang="ts">` + Pinia), factory DI patterns, and test runner rules **override** these generic defaults.

## 1. TypeScript Strictness
- **Zero `any`**: Use `unknown` with type guards when shape is uncertain.
- **Type-Only Imports**: Use `import type { Foo } from '@/types/Foo'`.
- **Enums**: Prefer `as const` objects + union types over runtime TypeScript `enum`.
- **Readonly Injections**: Treat `inject(...)` dependencies and store references as `readonly`.

## 2. Component Architecture & Lifecycle
- **Small Leaf-First Components**: Extract child components if `<template>` exceeds ~80 lines; use `computed` instead of complex inline template expressions.
- **Stable Keys**: Always bind unique domain IDs to `:key` on `v-for` (never array index on mutable lists).
- **Symmetric Cleanup**: Every `addEventListener`, `setInterval`, `setTimeout`, or subscription registered in `onMounted` or a `watch` (especially `Escape` handlers in modals) MUST be removed in `onUnmounted`.

## 3. State, API Layer & Security
- **No Raw HTTP in Components**: Route all calls through typed API modules and store actions/composables; keep `isLoading` and `error` state in stores.
- **No Cross-Store Direct Mutation**: Compose multiple stores at the composable/component boundary.
- **XSS Prevention**: Render text with `{{ }}` or `v-text`; NEVER bind unsanitized user input to `v-html`.

## 4. Accessibility & Performance
- **WCAG AA**: Provide `aria-label` on icon-only buttons, ensure Tab/Enter/Escape keyboard flows and modal focus traps, and maintain >= 4.5:1 text contrast.
- **Performance**: Lazy-load heavy views/components (`defineAsyncComponent`), keep static style objects out of reactive `computed`, and use named tree-shaken imports (`import { debounce } from 'lodash-es'`).

## 5. Verification & Surgical Formatting
- Run typecheck (`npx vue-tsc --noEmit`), ESLint on changed files (`npx eslint <changed-files>`), and unit tests (`npm test`).
- **NEVER run `prettier --write` globally across `src/` or existing untouched files.** Keep git diffs strictly scoped to the feature; only format newly created files if required by the repository.
