// Example page for the example server's REST API, using a client generated
// from its OpenAPI description: `openapi-typescript` for the types and
// `openapi-fetch` for the calls, plus `rest_streams.ts` for live task events
// (Server-Sent Events) and chat (WebSocket). Served by the server itself at
// /app/index.html, so requests are same-origin and need no CORS.

import createClient, { type Middleware } from 'openapi-fetch';
import type { components, paths } from './api';
import { readEvents, RestSocket, RestStreamError } from './rest_streams';

type Project = components['schemas']['Project'];
type TaskPriority = components['schemas']['TaskPriority'];
type Problem = components['schemas']['Problem'];
type TaskEvent = components['schemas']['TaskEvent'];
type ChatMessage = components['schemas']['ChatMessage'];

/** The typed REST client; paths are absolute (`/api/v1/...`). */
const api = createClient<paths>({ baseUrl: location.origin });

/** Sends the token picked on the page as a bearer token. */
const auth: Middleware = {
  onRequest({ request }) {
    const value = token();
    if (value) request.headers.set('Authorization', `Bearer ${value}`);
    return request;
  },
};
api.use(auth);

/** The project whose tasks are shown, and its last ETag. */
let selected: { project: Project; etag: string | null } | null = null;

/** Stops the live events of the previously selected project. */
let stopEvents: AbortController | null = null;

/** The open chat socket, if any. */
let chat: RestSocket<ChatMessage, ChatMessage> | null = null;

/** The token picked on the page, if any. */
function token(): string | undefined {
  return element<HTMLSelectElement>('token').value || undefined;
}

/** The element with [id], typed as [T]. */
function element<T extends HTMLElement>(id: string): T {
  return document.getElementById(id) as T;
}

/** Shows [text] in the log, newest first. */
function log(text: string): void {
  const entry = document.createElement('pre');
  entry.textContent = text;
  element('log').prepend(entry);
}

/** Logs an RFC 9457 problem returned by the server. */
function logProblem(action: string, problem: Problem | undefined): void {
  log(`${action} failed:\n${JSON.stringify(problem, null, 2)}`);
}

/** Loads and lists all projects. */
async function loadProjects(): Promise<void> {
  const { data, error } = await api.GET('/api/v1/projects');
  const list = element('projects');
  list.replaceChildren();
  if (error) return logProblem('Listing projects', error);
  for (const project of data) {
    const item = document.createElement('li');
    const button = document.createElement('button');
    button.textContent = project.name + (project.archived ? ' (archived)' : '');
    button.onclick = () => selectProject(project.id!);
    item.append(button);
    list.append(item);
  }
}

/** Creates a project from the form; logs the `Location` header. */
async function createProject(event: SubmitEvent): Promise<void> {
  event.preventDefault();
  const input = element<HTMLInputElement>('project-name');
  const { data, error, response } = await api.POST('/api/v1/projects', {
    body: { name: input.value },
  });
  if (error) return logProblem('Creating a project', error);
  log(
    `Created "${data.name}" (${response.status}), ` +
      `Location: ${response.headers.get('location')}`,
  );
  input.value = '';
  await loadProjects();
}

/** Shows project [id] and its tasks; remembers its ETag. */
async function selectProject(id: string): Promise<void> {
  const { data, error, response } = await api.GET('/api/v1/projects/{id}', {
    params: { path: { id } },
  });
  if (error) return logProblem('Loading the project', error);
  selected = { project: data, etag: response.headers.get('etag') };
  element('project-title').textContent =
    `${data.name} (ETag ${selected.etag})`;
  element('project').hidden = false;
  await loadTasks();
  void followEvents(id);
}

/** Logs each new task in project [id] as it is created, over SSE. */
async function followEvents(id: string): Promise<void> {
  stopEvents?.abort();
  const controller = new AbortController();
  stopEvents = controller;
  try {
    for await (const { event, data } of readEvents<TaskEvent>(
      '/api/v1/live/events',
      { query: { projectId: id }, token: token(), signal: controller.signal },
    )) {
      log(`Live ${event}: task "${data.task.title}" [${data.task.priority}]`);
      await loadTasks();
    }
  } catch (error) {
    if (error instanceof RestStreamError) {
      logProblem('Following live events', error.problem);
    } else {
      log(`Live events stopped: ${error}`);
    }
  }
}

/** Asks whether the selected project changed, using `If-None-Match`. */
async function checkForChanges(): Promise<void> {
  if (!selected) return;
  const id = selected.project.id!;
  const { response } = await api.GET('/api/v1/projects/{id}', {
    params: { path: { id } },
    headers: { 'If-None-Match': selected.etag ?? '' },
    cache: 'no-store',
  });
  log(
    response.status === 304
      ? `"${selected.project.name}" is unchanged (304 Not Modified).`
      : `"${selected.project.name}" changed (${response.status}); reloading.`,
  );
  if (response.status !== 304) await selectProject(id);
}

/** Lists the selected project's tasks. */
async function loadTasks(): Promise<void> {
  if (!selected) return;
  const { data, error } = await api.GET('/api/v1/projects/{projectId}/tasks', {
    params: { path: { projectId: selected.project.id! } },
  });
  const list = element('tasks');
  list.replaceChildren();
  if (error) return logProblem('Listing tasks', error);
  for (const task of data) {
    const item = document.createElement('li');
    item.textContent = `${task.title} [${task.priority}]`;
    list.append(item);
  }
}

/** Creates a task in the selected project from the form. */
async function createTask(event: SubmitEvent): Promise<void> {
  event.preventDefault();
  if (!selected) return;
  const title = element<HTMLInputElement>('task-title');
  const priority = element<HTMLSelectElement>('task-priority');
  const { error } = await api.POST('/api/v1/projects/{projectId}/tasks', {
    params: { path: { projectId: selected.project.id! } },
    body: { title: title.value, priority: priority.value as TaskPriority },
  });
  if (error) return logProblem('Creating a task', error);
  title.value = '';
  await loadTasks();
}

/** Joins the chat room from the form, or leaves the current one. */
function toggleChat(event: SubmitEvent): void {
  event.preventDefault();
  if (chat) return chat.close();
  const room = element<HTMLInputElement>('chat-room').value;
  const socket = RestSocket.open<ChatMessage, ChatMessage>(
    '/api/v1/chat/join',
    {
      query: { room },
      token: token(),
      onMessage: (message) => {
        const item = document.createElement('li');
        item.textContent = `${message.sender ?? '?'}: ${message.text}`;
        element('chat-messages').append(item);
      },
    },
  );
  chat = socket;
  element('chat-join').textContent = 'Leave';
  element('chat-send-form').hidden = false;
  void socket.closed.then(({ code, reason }) => {
    log(`Chat closed: ${code}${reason ? ` (${reason})` : ''}`);
    chat = null;
    element('chat-join').textContent = 'Join';
    element('chat-send-form').hidden = true;
  });
}

/** Sends the typed chat message. */
function sendChat(event: SubmitEvent): void {
  event.preventDefault();
  const input = element<HTMLInputElement>('chat-text');
  chat?.send({ text: input.value });
  input.value = '';
}

element<HTMLFormElement>('project-form').onsubmit = createProject;
element<HTMLFormElement>('chat-form').onsubmit = toggleChat;
element<HTMLFormElement>('chat-send-form').onsubmit = sendChat;
element<HTMLFormElement>('task-form').onsubmit = createTask;
element('check').onclick = checkForChanges;
element('token').onchange = loadProjects;
void loadProjects();
