import { Injectable, inject } from '@angular/core';
import { Observable, Subject } from 'rxjs';
import { environment } from '../../../environments/environment';
import { AuthService } from './auth.service';

export interface SseFlowEvent {
  event: 'reencaminado' | 'avance_produccion' | string;
  data: any;
}

@Injectable({
  providedIn: 'root',
})
export class FlowEventsService {
  private readonly auth = inject(AuthService);
  private readonly apiUrl = environment.apiUrl;

  /**
   * Conecta al canal SSE GET /api/flows/:id/events?stream=true enviando el JWT en Authorization,
   * con reconexión automática usando backoff exponencial (RNF-07: 1s, 2s, 4s, ..., máx 30s).
   */
  connect(instanceId: number): Observable<SseFlowEvent> {
    const subject = new Subject<SseFlowEvent>();
    let closed = false;
    let attempt = 0;
    let abortController: AbortController | null = null;
    let reconnectTimer: ReturnType<typeof setTimeout> | null = null;

    const startStream = async () => {
      if (closed) return;
      abortController = new AbortController();
      const token = this.auth.getToken();
      const url = `${this.apiUrl}/flows/${instanceId}/events?stream=true`;

      try {
        const response = await fetch(url, {
          method: 'GET',
          headers: {
            Accept: 'text/event-stream',
            ...(token ? { Authorization: `Bearer ${token}` } : {}),
          },
          signal: abortController.signal,
        });

        if (!response.ok || !response.body) {
          throw new Error(`SSE HTTP ${response.status}`);
        }

        // Conexión establecida: reiniciar backoff
        attempt = 0;
        const reader = response.body.getReader();
        const decoder = new TextDecoder('utf-8');
        let buffer = '';

        while (!closed) {
          const { value, done } = await reader.read();
          if (done) break;
          buffer += decoder.decode(value, { stream: true });

          const frames = buffer.split('\n\n');
          buffer = frames.pop() ?? '';

          for (const frame of frames) {
            this.parseFrame(frame, subject);
          }
        }
      } catch (err: any) {
        if (closed || err?.name === 'AbortError') return;
      }

      if (!closed) {
        const delayMs = Math.min(30000, 1000 * Math.pow(2, attempt));
        attempt += 1;
        reconnectTimer = setTimeout(() => startStream(), delayMs);
      }
    };

    startStream();

    return new Observable<SseFlowEvent>((subscriber) => {
      const sub = subject.subscribe(subscriber);
      return () => {
        closed = true;
        sub.unsubscribe();
        if (reconnectTimer) clearTimeout(reconnectTimer);
        if (abortController) abortController.abort();
        subject.complete();
      };
    });
  }

  private parseFrame(frame: string, subject: Subject<SseFlowEvent>): void {
    const lines = frame.split('\n');
    let eventName = 'message';
    const dataLines: string[] = [];

    for (const line of lines) {
      if (line.startsWith(':') || line.trim() === '') continue;
      if (line.startsWith('event:')) {
        eventName = line.slice(6).trim();
      } else if (line.startsWith('data:')) {
        dataLines.push(line.slice(5).trim());
      }
    }

    if (dataLines.length === 0) return;
    const rawData = dataLines.join('\n');
    try {
      const parsed = JSON.parse(rawData);
      subject.next({ event: eventName, data: parsed });
    } catch {
      subject.next({ event: eventName, data: rawData });
    }
  }
}
