// Typed clients for the REST streams the generated OpenAPI client cannot
// cover: Server-Sent Events (Stream methods) and WebSockets (Stream methods
// that take an incoming Stream). Paths and query params are checked against
// the generated `paths`; item types are given by the caller, because OpenAPI
// 3.1 has no standard place for them (the spec puts them in `x-sse-item` and
// `x-websocket`).

import type { components, paths } from './api';

/** An RFC 9457 problem, as sent before a stream opens. */
type Problem = components['schemas']['Problem'];

/** Paths that have a GET operation (every stream route is a GET). */
type GetPath = {
  [P in keyof paths]: paths[P] extends { get: object } ? P : never;
}[keyof paths];

/** The query params of the GET operation on [P]. */
type QueryOf<P extends GetPath> = paths[P] extends {
  get: { parameters: { query?: infer Q } };
}
  ? Q
  : never;

/** Close codes the server uses for WebSockets (`RestCloseCode` in Dart). */
export const RestCloseCode = {
  normal: 1000,
  badRequest: 4400,
  unauthenticated: 4401,
  forbidden: 4403,
  unsupportedData: 4415,
  internalError: 4500,
} as const;

/** A stream that the server refused before it opened, with its problem. */
export class RestStreamError extends Error {
  /** Creates the error for HTTP [status] and the server's [problem]. */
  constructor(
    readonly status: number,
    readonly problem: Problem | undefined,
  ) {
    super(problem?.detail ?? problem?.title ?? `HTTP ${status}`);
  }
}

/** One Server-Sent Event: the item's class name and the decoded item. */
export interface RestEvent<T> {
  event: string;
  data: T;
}

/** The absolute URL of [path] with the defined values of [query]. */
function streamUrl(path: string, query: object | undefined): URL {
  const url = new URL(path, location.origin);
  for (const [key, value] of Object.entries(query ?? {})) {
    if (value !== undefined && value !== null) {
      url.searchParams.set(key, String(value));
    }
  }
  return url;
}

/**
 * Reads the Server-Sent Events of the Stream method at [path], decoding each
 * item as [T]. Ends when the server ends the stream or [signal] aborts.
 *
 * Uses `fetch` rather than `EventSource`, which cannot send an
 * `Authorization` header. Throws [RestStreamError] when the server answers
 * with an error instead of a stream.
 */
export async function* readEvents<T, P extends GetPath = GetPath>(
  path: P,
  options: { query?: QueryOf<P>; token?: string; signal?: AbortSignal } = {},
): AsyncGenerator<RestEvent<T>> {
  const response = await fetch(streamUrl(path, options.query ?? undefined), {
    headers: {
      Accept: 'text/event-stream',
      ...(options.token ? { Authorization: `Bearer ${options.token}` } : {}),
    },
    signal: options.signal,
  });
  if (!response.ok || !response.body) {
    const problem = await response.json().catch(() => undefined);
    throw new RestStreamError(response.status, problem);
  }

  const reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
  let buffer = '';
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) return;
      buffer += value.replaceAll('\r\n', '\n');
      let end: number;
      while ((end = buffer.indexOf('\n\n')) >= 0) {
        const block = buffer.slice(0, end);
        buffer = buffer.slice(end + 2);
        const event = parseEvent<T>(block);
        if (event) yield event;
      }
    }
  } catch (error) {
    if (options.signal?.aborted) return;
    throw error;
  } finally {
    reader.releaseLock();
  }
}

/** Parses one event block; `null` for comments such as `: ping`. */
function parseEvent<T>(block: string): RestEvent<T> | null {
  let event = 'message';
  const data: string[] = [];
  for (const line of block.split('\n')) {
    if (line.startsWith(':')) continue;
    const colon = line.indexOf(':');
    const field = colon < 0 ? line : line.slice(0, colon);
    const value = colon < 0 ? '' : line.slice(colon + 1).replace(/^ /, '');
    if (field === 'event') event = value;
    if (field === 'data') data.push(value);
  }
  return data.length ? { event, data: JSON.parse(data.join('\n')) as T } : null;
}

/**
 * A WebSocket to a Stream method that takes an incoming Stream: sends [In]
 * messages and receives [Out] messages.
 *
 * Authenticates with the first message, `{"token": …}`, as the server
 * requires; messages passed to [send] before the socket opens are queued.
 */
export class RestSocket<In, Out> {
  /** Resolves with the close code and reason once the socket has closed. */
  readonly closed: Promise<{ code: number; reason: string }>;

  private readonly socket: WebSocket;
  private readonly pending: In[] = [];

  /**
   * Opens a socket to [path] with [query], authenticating with [token]
   * (none for public routes), and calls [onMessage] for each message.
   */
  constructor(
    path: GetPath,
    options: {
      query?: object;
      token?: string;
      onMessage: (message: Out) => void;
    },
  ) {
    const url = streamUrl(path, options.query);
    url.protocol = url.protocol === 'https:' ? 'wss:' : 'ws:';
    this.socket = new WebSocket(url);
    this.socket.onopen = () => {
      this.socket.send(JSON.stringify({ token: options.token ?? null }));
      for (const message of this.pending.splice(0)) this.send(message);
    };
    this.socket.onmessage = (event) =>
      options.onMessage(JSON.parse(event.data as string) as Out);
    this.closed = new Promise((resolve) => {
      this.socket.onclose = (event) =>
        resolve({ code: event.code, reason: event.reason });
    });
  }

  /** Opens a typed socket to [path], with its query params checked. */
  static open<In, Out, P extends GetPath = GetPath>(
    path: P,
    options: {
      query?: QueryOf<P>;
      token?: string;
      onMessage: (message: Out) => void;
    },
  ): RestSocket<In, Out> {
    return new RestSocket<In, Out>(path, {
      ...options,
      query: options.query ?? undefined,
    });
  }

  /** Sends [message], or queues it until the socket has opened. */
  send(message: In): void {
    if (this.socket.readyState === WebSocket.CONNECTING) {
      this.pending.push(message);
    } else {
      this.socket.send(JSON.stringify(message));
    }
  }

  /** Closes the socket normally. */
  close(): void {
    this.socket.close(RestCloseCode.normal);
  }
}
