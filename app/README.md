# Travora AI – Flutter Android Companion App (`/app`)

Advanced, animated **Flutter (Material 3 + Aurora Glassmorphism)** Android application for **Travora AI**.

## Implemented Features
1. **Explore & AI Plan (`lib/screens/explore_tab.dart`):**
   * Animated Aurora Gradient background (`CustomPainter`) & Custom Budget Ring.
   * AI Trip Architect modal (Destination, Days, Budget, Vibe generator).
   * **Weather Disruption Shield:** Live 4-step pipeline (`OpenClaw -> n8n -> RAG -> MCP`) that fires a real POST request to **n8n Cloud** and auto-swaps outdoor Day 2 activities into indoor alternatives.
2. **Smart Group Split & FinTech (`lib/screens/split_tab.dart`):**
   * Natural-language expense parser (`"Dinner 1800 paid by Rohan"`).
   * **Greedy Minimum-Cashflow Graph Algorithm** (`lib/services/settlement_engine.dart`) computing minimum UPI transfers + `upi://pay` deep links.
3. **Insider RAG & Scam-Shield (`lib/screens/rag_tab.dart`):**
   * Semantic search across curated destination scam warnings, hidden local eats, and permit rules.
4. **Live n8n & Custom MCP Console (`lib/screens/agent_tab.dart`):**
   * Live webhook bridge to `utkarsh006.app.n8n.cloud/webhook/tripcraft-event`.
   * 5 Custom MCP Tools interactive runner + Night-Travel Safe Check-In SOS ping.
5. **Smart Weather-Aware Packing Vault (`lib/screens/packing_tab.dart`):**
   * Animated progress ring + auto-added rain gear when storm alerts trigger.

## Run on Your Connected Android Phone
```powershell
cd "c:\Users\Asus\OneDrive\Desktop\Winter School\app"
flutter run
```
## Build Release APK
```powershell
flutter build apk --release
```
