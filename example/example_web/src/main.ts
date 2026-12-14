// Example page for the example server's REST API, using a client generated
// from its OpenAPI description: `openapi-typescript` for the types and
// `openapi-fetch` for the calls. Served by the server itself at
// /web/app/index.html, so requests are same-origin and need no CORS.

import createClient, { type Middleware } from 'openapi-fetch';
import type { components, paths } from './api';

type Project = components['schemas']['Project'];
type TaskPriority = components['schemas']['TaskPriority'];
type Problem = components['schemas']['Problem'];

/** The typed REST client; paths are absolute (`/api/v1/...`). */
const api = createClient<paths>({ baseUrl: location.origin });

/** Sends the token picked on the page as a bearer token. */
const auth: Middleware = {
  onRequest({ request }) {
    const token = element<HTMLSelectElement>('token').value;
    if (token) request.headers.set('Authorization', `Bearer ${token}`);
    return request;
  },
};
api.use(auth);

/** The project whose tasks are shown, and its last ETag. */
let selected: { project: Project; etag: string | null } | null = null;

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

element<HTMLFormElement>('project-form').onsubmit = createProject;
element<HTMLFormElement>('task-form').onsubmit = createTask;
element('check').onclick = checkForChanges;
element('token').onchange = loadProjects;
void loadProjects();
