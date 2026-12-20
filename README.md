# OnTimely

A simple macOS app that reminds you to start your tasks and finish before their deadlines. Requires macOS 14 or later.

## How to use

On first launch, a quick setup lets you choose reminder defaults and automatic updates. Choose **Use current settings** to skip it.

**Today** opens on launch. It shows the next available task, other work for today, completed tasks and a preview of tomorrow. Choose **Plan a task** to start with today's date, or use Inbox for quick capture.

**Quick Add** works from any app while OnTimely is running, even with its window closed. Press **Control–Shift–Space**, type a task name and press **Return** to save it to Inbox. Press **Escape** to discard the draft. Clicking elsewhere hides the field and keeps your draft until you reopen it or quit OnTimely. Change or disable the shortcut in **Settings → Quick Add**.

1. **Add a task.** In Inbox, click **Add task** or press **⌘N**, type a task, and press Return. Inbox tasks stay quiet until you plan them.
2. **Plan it.** Click **Plan** and choose the deadline, how long the task will take, and when you want to start.
3. **Turn on reminders.** Review your plan, click **Activate reminders**, and allow macOS notifications. Your task moves to Active.
4. **Start working.** Click **Start** when you begin. The sleep icon snoozes a reminder. OnTimely may ask you to **Confirm** again at your latest safe start.
5. **Finish.** Click the circle beside a finished task to stop reminders and move it to Done. **Undo** restores the last completion for seven seconds.

Click a task title in Today or Active to expand its timing details and choose **Edit plan**. Use a task's menu to rename, delete, or return it to Inbox. To reuse a completed task, choose **Reopen in Inbox** in Done.

Keep OnTimely running for reminders. You can close its window and leave the app open.

## Custom sections

Click **+** beside **My Sections**, enter a name, choose a color, and pick an SF Symbol or a single emoji. Right-click a section to edit or delete it. Deleting a section also removes its modules and content. Open a section and choose **Add modules** to add text, picture, calendar, or web modules. Drag a module by its header to move it and use its corner handle to resize it on the grid. Changes save on this Mac. Web modules use HTTP or HTTPS pages and need an internet connection to load.

Custom section data is stored locally on this Mac. Calendar imports and app update checks continue to use their existing network connections.

## Importing ManageBac tasks

Open a ManageBac `webcal://` link and choose **OnTimely** to open the import screen with the link filled in. You can also open **Calendar → Import calendar** at the top right and paste a subscription link. Choose your school's time zone, preview upcoming assignments, and import them. Past-due assignments are skipped. ManageBac task deadlines use the event's start time; the later end of its calendar display block is ignored. Other calendar feeds use their timed event's end, and to-do feeds use their explicit due time. All-day events and recurring series are excluded.

Imported assignments activate reminders automatically. Deadlines at or before **4:20 p.m.** get a suggested start at **7 p.m. the previous day** and latest start at **10 p.m.** Later deadlines get **6:50 p.m.** and **9 p.m.** on their due day. If those times would reach or pass the deadline, reminders use **2 hours before** and **1 hour before** instead. Submission reminders use your existing preferences.

Choose **Edit plan** on an imported task to edit its deadline and reminder times without entering an estimated duration. Calendar refreshes preserve your edits, completed tasks, and dismissed entries. Previously imported assignments remain visible when overdue. Subscriptions refresh on launch and every 15 minutes while the app runs. Reopen **Import calendar** to refresh manually or disconnect. Disconnecting preserves your tasks. Private subscription links are stored in this Mac's Keychain.

## Settings and shortcuts

Open **Settings** with **⌘,** to change reminder defaults and update preferences. To check for updates manually, choose **OnTimely → Check for Updates…**.

- **⌘N** — Add a task, a note in Notes, or a subscription in Payments
- **⌃⇧Space** — Quick Add to Inbox from any app (default)
- **⌘0** — Today
- **⌘1** — Inbox
- **⌘2** — Active
- **⌘3** — Done
- **⌘4** — Calendar
- **⌘5** — Notes
- **⌘6** — Payments

## License

Copyright © 2026 SimonLM. OnTimely is licensed under the [MIT License](LICENSE).

The bundled Sparkle updater has its own [license and third-party notices](OnTimely/Resources/Sparkle-LICENSE.txt).
