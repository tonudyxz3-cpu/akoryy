# Настройка Supabase для akoryy

## 1. Создай проект
1. Зайди на [supabase.com](https://supabase.com) → **New Project**.
2. В разделе **Authentication → Providers → Email** отключи **Confirm email** (чтобы вход работал сразу после регистрации).

## 2. Примени SQL-миграции
Открой **SQL Editor → New query** и по очереди выполни файлы из папки `supabase/migrations/`:
1. `0001_profiles_auth.sql` — таблица `profiles`, автосоздание профиля, RLS, bucket `avatars`
2. `0002_roles_admin.sql` — защита ролей (триггер + RLS), Storage-политики, админ-RPC
3. `0003_quests.sql` — история прослушиваний, античит (≥ 55%), ежедневные задания, пул трендовых артистов
4. `0004_rooms.sql` — приватные комнаты совместного прослушивания + Realtime

## 3. Подключи ключи в проект
1. В Supabase открой **Project Settings → API** и скопируй:
   - **Project URL** (`SUPABASE_URL`)
   - **anon public** ключ (`SUPABASE_ANON_KEY`) — **не** `service_role`!
2. Скопируй `.env.example` в `.env` и вставь значения:
   ```env
   SUPABASE_URL=https://xxxx.supabase.co
   SUPABASE_ANON_KEY=eyJ...
   ```
3. Запускай или собирай приложение с передачей `.env`:
   ```bash
   flutter run --dart-define-from-file=.env
   flutter build apk --release --dart-define-from-file=.env
   ```

## 4. Как назначить роль `admin` своему главному аккаунту
1. Зарегистрируй свой основной аккаунт прямо в приложении akoryy (например, с логином `ivan`).
2. Открой в Supabase **SQL Editor** и выполни:
   ```sql
   update public.profiles
   set role = 'admin'
   where lower(username) = lower('ТВОЙ_ЛОГИН');
   ```
3. Проверь результат:
   ```sql
   select username, role from public.profiles where role = 'admin';
   ```
4. Потяни экран «Профиль» вниз для обновления (или перезапусти приложение) — в профиле и шапке появится кнопка **Админ-панель**, где можно искать пользователей по `username`, смотреть статистику, выдавать роли (`listener` / `vibe` / `hifi` / `legend` / `admin`) и управлять трендовыми артистами.
