const API = '/api/tasks';
let allTasks = [];
let currentFilter = 'all';

async function fetchTasks() {
  const res = await fetch(API + '/');
  if (!res.ok) throw new Error('Failed to fetch tasks');
  return res.json();
}

async function createTask(title, description) {
  const res = await fetch(API + '/', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ title, description, completed: false }),
  });
  if (!res.ok) throw new Error('Failed to create task');
  return res.json();
}

async function toggleTask(id, completed) {
  const res = await fetch(`${API}/${id}`, {
    method: 'PUT',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ completed }),
  });
  if (!res.ok) throw new Error('Failed to update task');
  return res.json();
}

async function deleteTask(id) {
  const res = await fetch(`${API}/${id}`, { method: 'DELETE' });
  if (!res.ok) throw new Error('Failed to delete task');
}

function showToast(message, type = 'success') {
  let toast = document.getElementById('toast');
  if (!toast) {
    toast = document.createElement('div');
    toast.id = 'toast';
    document.body.appendChild(toast);
  }
  toast.className = `toast ${type}`;
  toast.textContent = message;
  clearTimeout(toast._timer);
  toast._timer = setTimeout(() => { toast.classList.add('hidden'); }, 2500);
}

function renderTasks() {
  const list = document.getElementById('tasks');
  const empty = document.getElementById('empty-state');
  const count = document.getElementById('task-count');

  const filtered = allTasks.filter(t => {
    if (currentFilter === 'active') return !t.completed;
    if (currentFilter === 'completed') return t.completed;
    return true;
  });

  count.textContent = allTasks.length;
  list.innerHTML = '';
  empty.style.display = filtered.length === 0 ? 'block' : 'none';

  filtered.forEach(task => {
    const li = document.createElement('li');
    li.className = `task-item${task.completed ? ' completed' : ''}`;
    li.dataset.id = task.id;
    li.innerHTML = `
      <input type="checkbox" ${task.completed ? 'checked' : ''} aria-label="Toggle complete" />
      <div class="task-content">
        <div class="task-title">${escapeHtml(task.title)}</div>
        ${task.description ? `<div class="task-desc">${escapeHtml(task.description)}</div>` : ''}
      </div>
      <div class="task-actions">
        <button class="btn-delete" aria-label="Delete task">Delete</button>
      </div>
    `;

    li.querySelector('input[type=checkbox]').addEventListener('change', async e => {
      try {
        const updated = await toggleTask(task.id, e.target.checked);
        const idx = allTasks.findIndex(t => t.id === task.id);
        if (idx !== -1) allTasks[idx] = updated;
        renderTasks();
      } catch {
        showToast('Failed to update task', 'error');
      }
    });

    li.querySelector('.btn-delete').addEventListener('click', async () => {
      try {
        await deleteTask(task.id);
        allTasks = allTasks.filter(t => t.id !== task.id);
        renderTasks();
        showToast('Task deleted');
      } catch {
        showToast('Failed to delete task', 'error');
      }
    });

    list.appendChild(li);
  });
}

function escapeHtml(str) {
  const div = document.createElement('div');
  div.appendChild(document.createTextNode(str));
  return div.innerHTML;
}

document.getElementById('task-form').addEventListener('submit', async e => {
  e.preventDefault();
  const title = document.getElementById('title').value.trim();
  const description = document.getElementById('description').value.trim();
  if (!title) return;
  try {
    const task = await createTask(title, description);
    allTasks.unshift(task);
    renderTasks();
    e.target.reset();
    showToast('Task created!');
  } catch {
    showToast('Failed to create task', 'error');
  }
});

document.querySelectorAll('.filter-btn').forEach(btn => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('.filter-btn').forEach(b => b.classList.remove('active'));
    btn.classList.add('active');
    currentFilter = btn.dataset.filter;
    renderTasks();
  });
});

(async () => {
  try {
    allTasks = await fetchTasks();
    renderTasks();
  } catch {
    showToast('Could not connect to API', 'error');
  }
})();
