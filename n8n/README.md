# Travora AI – n8n Autonomous Travel Workflow Guide

Is folder mein **Travora AI** ka complete 7-node **n8n automation workflow** hai (`tripcraft-workflow.json`).

## Workflow Kya Karta Hai?
1. **`Trip Event Webhook`** (`POST /webhook/tripcraft-event`): Android App, Web, ya Scheduled Check se trip event receive karta hai.
2. **`Parse & Classify Trip Risk`**: Weather (`HEAVY_RAIN`, `STORM`, `LANDSLIDE`, `CLEAR`) aur trip payload analyze karke Risk Score (`0-100`) aur `requires_replan` decide karta hai.
3. **`Call Travora RAG + MCP`**: Backend ke RAG + MCP engine ko call karke affected outdoor activities ko indoor alternatives se replace karta hai.
4. **`Disruption Detected?`**: Agar weather risk High/Critical hai toh `true` branch chalata hai; warna seedha clean JSON response deta hai.
5. **`OpenClaw Live Weather Probe`**: Live weather & tourist advisory portal verify karta hai.
6. **`Notify Group (App + Discord)`**: Sab trip members ko updated plan & safety alert bhejta hai.
7. **`Respond to Travora App`**: Structured JSON response return karta hai.

---

## Apne n8n Cloud (`utkarsh006.app.n8n.cloud`) Par Import Kaise Karein?
1. Left sidebar par **`+`** click karke naya workflow banao (purane AegisOps workflow ko delete/archive kar sakte ho).
2. Top-right **`...`** $\rightarrow$ **"Import from File..."** $\rightarrow$ **`n8n/tripcraft-workflow.json`** select karo.
3. Top-right **`Publish`** par click karo.

## 1-Line PowerShell Test Command
Workflow ko Test (`Listen for test event`) ya `Publish` karne ke baad PowerShell mein chalao:

```powershell
Invoke-RestMethod -Uri "https://utkarsh006.app.n8n.cloud/webhook-test/tripcraft-event" -Method POST -ContentType "application/json" -Body '{"trip_id":"TRIP-GOA-01","destination":"Goa, India","event_type":"WEATHER_CHECK","weather_condition":"HEAVY_RAIN","day_number":2,"group_size":4}'
```

*(Publish karne ke baad URL mein `/webhook-test/` ki jagah `/webhook/` use karna: `https://utkarsh006.app.n8n.cloud/webhook/tripcraft-event`)*
