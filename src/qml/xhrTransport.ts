import type { HttpRequest, HttpResponse, Transport } from "../core/types.ts";

/** Subset of XMLHttpRequest available in the QML JavaScript engine. */
interface QmlXhr {
    readyState: number;
    status: number;
    responseText: string;
    timeout?: number;
    onreadystatechange: (() => void) | null;
    getResponseHeader?(name: string): string | null;
    open(method: string, url: string, async: boolean): void;
    setRequestHeader(name: string, value: string): void;
    send(body?: string): void;
}

// Global of the QML engine. Referenced directly: V4 ES modules have no `globalThis`.
declare const XMLHttpRequest: new () => QmlXhr;

const DONE = 4;
export const TIMEOUT_MS = 20_000;

/** Receives one line per finished request; the host decides whether to print it. */
export type RequestLog = (line: string) => void;

/** Response headers worth logging: they tell when the service accepts requests again. */
const RATE_HEADERS = ["Retry-After", "X-RateLimit-Limit", "X-RateLimit-Remaining", "X-RateLimit-Reset"];

/**
 * Transport backed by the QML engine's XMLHttpRequest. Network failures resolve
 * with status 0 (never reject) so the API layer reports them uniformly.
 *
 * With `log`, every finished request is described as "GET <url> -> 200 in 120 ms (2 in
 * flight)", plus the rate limit headers of a 429. Headers (the API key) are never logged.
 */
export function createXhrTransport(factory?: () => QmlXhr, log?: RequestLog): Transport {
    const make = factory ?? (() => new XMLHttpRequest());
    let inFlight = 0;
    return (request: HttpRequest) =>
        new Promise<HttpResponse>(resolve => {
            let settled = false;
            const started = Date.now();
            inFlight++;
            const finish = (status: number, body: string, xhr?: QmlXhr) => {
                if (settled) return;
                settled = true;
                inFlight--;
                if (log) log(describe(request, status, Date.now() - started, inFlight, xhr));
                resolve({ status, body });
            };
            try {
                const xhr = make();
                xhr.onreadystatechange = () => {
                    if (xhr.readyState === DONE) finish(xhr.status, xhr.responseText ?? "", xhr);
                };
                xhr.open(request.method, request.url, true);
                for (const [name, value] of Object.entries(request.headers)) xhr.setRequestHeader(name, value);
                if ("timeout" in xhr) xhr.timeout = TIMEOUT_MS;
                if (request.body !== null) xhr.send(request.body);
                else xhr.send();
            } catch (error) {
                finish(0, String(error));
            }
        });
}

function describe(request: HttpRequest, status: number, ms: number, inFlight: number, xhr?: QmlXhr): string {
    let line = `${request.method} ${request.url} -> ${status} in ${ms} ms (${inFlight} in flight)`;
    if (status === 429 && xhr?.getResponseHeader) {
        const headers = RATE_HEADERS.map(name => [name, xhr.getResponseHeader?.(name)] as const)
            .filter(([, value]) => value)
            .map(([name, value]) => `${name}: ${value}`);
        if (headers.length > 0) line += ` [${headers.join(", ")}]`;
    }
    return line;
}
