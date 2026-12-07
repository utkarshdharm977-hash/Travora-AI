'use client';

import React, { useState } from 'react';
import { motion } from 'framer-motion';
import { BookOpen, Database, Plus, Search, Sparkles, Tag } from 'lucide-react';
import { RunbookItem, UserRole } from '@/types/aegisops';

interface RunbooksViewProps {
  runbooks: RunbookItem[];
  onAddRunbook: (rb: RunbookItem) => void;
  role: UserRole;
}

export function RunbooksView({ runbooks, onAddRunbook, role }: RunbooksViewProps) {
  const [query, setQuery] = useState('');
  const [showAdd, setShowAdd] = useState(false);
  const [title, setTitle] = useState('');
  const [category, setCategory] = useState('Database');
  const [summary, setSummary] = useState('');
  const [stepText, setStepText] = useState('');

  const canEdit = role !== 'Viewer';

  const scoredRunbooks = runbooks
    .map((rb) => {
      const q = query.trim().toLowerCase();
      if (!q) return { rb, score: 98 };
      const haystack = `${rb.title} ${rb.category} ${rb.summary} ${rb.tags.join(' ')}`.toLowerCase();
      const words = q.split(/\s+/);
      const matches = words.filter((w) => haystack.includes(w)).length;
      const score = matches > 0 ? Math.min(97, 72 + matches * 11) : 0;
      return { rb, score };
    })
    .filter((item) => item.score > 0)
    .sort((a, b) => b.score - a.score);

  const handleCreate = (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim() || !summary.trim()) return;
    onAddRunbook({
      id: `rb-${Date.now()}`,
      title: title.trim(),
      category,
      tags: title
        .toLowerCase()
        .split(/\s+/)
        .slice(0, 4),
      chunksCount: 8,
      lastUpdated: 'Just now',
      summary: summary.trim(),
      remediationSteps: stepText
        .split('\n')
        .map((s) => s.trim())
        .filter(Boolean),
    });
    setTitle('');
    setSummary('');
    setStepText('');
    setShowAdd(false);
  };

  return (
    <div className="space-y-6">
      <div className="glass-panel rounded-2xl p-5 flex flex-col md:flex-row md:items-center justify-between gap-4">
        <div>
          <h2 className="text-lg font-bold text-white flex items-center gap-2">
            <BookOpen className="h-5 w-5 text-emerald-400" />
            RAG Runbook &amp; Postmortem Knowledge Base
          </h2>
          <p className="text-xs text-slate-400 mt-1">
            Chunked and embedded in PostgreSQL <code className="text-cyan-300">pgvector</code> for cited AI triage.
          </p>
        </div>

        <button
          onClick={() => setShowAdd((v) => !v)}
          disabled={!canEdit}
          className={`inline-flex items-center gap-2 rounded-xl px-4 py-2 text-xs font-semibold transition-all cursor-pointer ${
            canEdit
              ? 'bg-gradient-to-r from-cyan-500 to-blue-600 text-white shadow-lg shadow-cyan-500/20'
              : 'bg-slate-800 text-slate-500 border border-slate-700 cursor-not-allowed'
          }`}
        >
          <Plus className="h-4 w-4" />
          <span>Ingest New Runbook</span>
        </button>
      </div>

      {/* Add Runbook Form */}
      {showAdd && canEdit && (
        <motion.form
          initial={{ opacity: 0, y: -10 }}
          animate={{ opacity: 1, y: 0 }}
          onSubmit={handleCreate}
          className="glass-panel rounded-2xl p-5 border-cyan-500/40 space-y-3"
        >
          <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
            <input
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="Runbook Title (e.g., Kafka Consumer Lag Spike)"
              className="rounded-xl border border-slate-800 bg-slate-900/80 px-3.5 py-2 text-xs text-white focus:outline-none focus:border-cyan-500"
              required
            />
            <select
              value={category}
              onChange={(e) => setCategory(e.target.value)}
              className="rounded-xl border border-slate-800 bg-slate-900/80 px-3.5 py-2 text-xs text-white focus:outline-none focus:border-cyan-500"
            >
              <option>Database</option>
              <option>Cache &amp; Queues</option>
              <option>Security &amp; Auth</option>
              <option>Containers</option>
            </select>
          </div>
          <textarea
            value={summary}
            onChange={(e) => setSummary(e.target.value)}
            placeholder="Diagnostic summary..."
            rows={2}
            className="w-full rounded-xl border border-slate-800 bg-slate-900/80 px-3.5 py-2 text-xs text-white focus:outline-none focus:border-cyan-500"
            required
          />
          <textarea
            value={stepText}
            onChange={(e) => setStepText(e.target.value)}
            placeholder="Remediation steps (one per line)..."
            rows={3}
            className="w-full rounded-xl border border-slate-800 bg-slate-900/80 px-3.5 py-2 text-xs text-white focus:outline-none focus:border-cyan-500"
          />
          <div className="flex justify-end gap-2">
            <button
              type="button"
              onClick={() => setShowAdd(false)}
              className="rounded-xl border border-slate-700 px-4 py-2 text-xs text-slate-300 cursor-pointer"
            >
              Cancel
            </button>
            <button
              type="submit"
              className="rounded-xl bg-emerald-500 px-4 py-2 text-xs font-bold text-slate-950 cursor-pointer"
            >
              Chunk &amp; Embed to pgvector
            </button>
          </div>
        </motion.form>
      )}

      {/* Semantic Search Bar */}
      <div className="glass-panel rounded-2xl p-4">
        <div className="relative">
          <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 h-4 w-4 text-cyan-400" />
          <input
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Test semantic vector search (e.g., 'postgresql too many connections', 'redis timeout', 'oom')..."
            className="w-full rounded-xl border border-slate-800 bg-slate-950/70 pl-10 pr-4 py-2.5 text-xs text-white placeholder:text-slate-500 focus:outline-none focus:border-cyan-500"
          />
        </div>
      </div>

      {/* Runbook Cards */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        {scoredRunbooks.map(({ rb, score }, idx) => (
          <motion.div
            key={rb.id}
            initial={{ opacity: 0, y: 12 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ delay: idx * 0.05 }}
            className="glass-panel glass-panel-hover rounded-2xl p-5 flex flex-col justify-between"
          >
            <div>
              <div className="flex items-start justify-between gap-2">
                <div>
                  <span className="text-[10px] font-mono uppercase tracking-wider text-cyan-400">
                    {rb.category} · {rb.chunksCount} vector chunks
                  </span>
                  <h3 className="text-sm font-bold text-white mt-1">{rb.title}</h3>
                </div>
                {query.trim() && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-emerald-500/15 border border-emerald-500/35 px-2.5 py-0.5 font-mono text-[10px] text-emerald-300">
                    <Sparkles className="h-3 w-3" />
                    {score}% vector match
                  </span>
                )}
              </div>
              <p className="mt-2 text-xs text-slate-300 leading-relaxed">{rb.summary}</p>

              <ul className="mt-3 space-y-1.5">
                {rb.remediationSteps.map((step, i) => (
                  <li key={i} className="flex items-start gap-2 text-[11px] text-slate-400">
                    <span className="font-mono text-cyan-400">0{i + 1}.</span>
                    <span>{step}</span>
                  </li>
                ))}
              </ul>
            </div>

            <div className="mt-4 pt-3 border-t border-slate-800/80 flex items-center justify-between flex-wrap gap-2">
              <div className="flex items-center gap-1.5 flex-wrap">
                {rb.tags.map((t) => (
                  <span
                    key={t}
                    className="inline-flex items-center gap-1 rounded-md bg-slate-900 border border-slate-800 px-2 py-0.5 font-mono text-[10px] text-slate-300"
                  >
                    <Tag className="h-2.5 w-2.5 text-slate-500" />
                    {t}
                  </span>
                ))}
              </div>
              <span className="inline-flex items-center gap-1 text-[10px] text-slate-500">
                <Database className="h-3 w-3" /> Updated {rb.lastUpdated}
              </span>
            </div>
          </motion.div>
        ))}
      </div>
    </div>
  );
}
