import { defineConfig } from 'vite';

export default defineConfig({
  base: './',
  build: {
    outDir: '../Sources/Typeitdown/Resources/WebEditor',
    emptyOutDir: true,
    assetsInlineLimit: 0,
    target: 'safari16',
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes('node_modules/mermaid') || id.includes('node_modules/d3') || id.includes('node_modules/cytoscape')) {
            return 'mermaid';
          }
          if (id.includes('node_modules/katex')) {
            return 'katex';
          }
          if (id.includes('node_modules/@codemirror') || id.includes('node_modules/@lezer')) {
            return 'codemirror';
          }
          if (id.includes('node_modules/@tiptap') || id.includes('node_modules/prosemirror')) {
            return 'tiptap';
          }
          return undefined;
        },
      },
    },
  },
});
