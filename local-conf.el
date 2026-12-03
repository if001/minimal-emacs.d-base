;;; pacakge -- local-conf.el  -*- lexical-binding: t; -*-
;;; commentary:
;;; summary:
;;; code:

(with-eval-after-load 'org
  (defun my/get-memo-file-path ()
    (yy-mm-file (concat work-directory "memo/") "memo"))
  ;; (defun my/get-task-file-path ()
  ;;   (yy-mm-file (concat work-directory "memo/") "task"))
  (defun my/get-task-file-path ()
    (concat work-directory "tasks.org"))

  (setq org-capture-templates
	'(
      ("m" "Memo" entry (file my/get-memo-file-path)
       "** %? :memo: \n:PROPERTIES:\n:CREATED: %U\n:TAG: memo\n:END:\n%i\n" :empty-lines 1 :tree-type day)
      ("a" "acc" entry (file my/get-memo-file-path)
       "** %? :acc: \n:PROPERTIES:\n:CREATED: %U\n:TAG: acc\n:END:\n%i\n" :empty-lines 1 :tree-type day)
      ("r" "Rad" entry (file my/get-memo-file-path)
       "** %? :rad: \n:PROPERTIES:\n:CREATED: %U\n:TAG: rad\n:END:\n%i\n" :empty-lines 1 :tree-type day)
      ("w" "Rad with Track" entry (file my/get-memo-file-path)
       "** タスク :rad:track: \n:PROPERTIES:\n:CREATED: %U\n:TAG: rad\n:END:\n%i\n" :empty-lines 1 :tree-type day)
      ("s" "Summary(集計)" entry (file my/get-memo-file-path)
       "** 集計 :summary: \n#+BEGIN: clocktable :scope file :match \"track\" :properties (\"CREATED\")\n #+END:\n%i%?\n" :empty-lines 1 :tree-type day)
      ;; ("s" "Micro Service" entry (file my/get-memo-file-path)
      ;;  "** %? :microservice: \n:PROPERTIES:\n:CREATED: %U\n:TAG: microservice\n:END:\n%i\n" :empty-lines 1 :tree-type day)
      ("p" "Posts" entry (file my/get-memo-file-path)
       "** %? :post: \n:PROPERTIES:\n:CREATED: %U\n:TAG: post\n:END:\n%i\n" :empty-lines 1 :tree-type day)
      ;; ("t" "Task" entry (file+datetree my/get-task-file-path)
      ;;  "** TODO %?" :empty-lines 0 :tree-type day)
      ("t" "Task" entry (file+headline my/get-task-file-path "Inbox")
       "* TODO %? \n:PROPERTIES:\n:CREATED: %U\n:END:\n")
      )
    )
  ;; (setq listfile (concat work-directory "list.org"))
  ;; (setq chatfile (concat work-directory "chats.org"))
  ;; (setq ideafile (concat work-directory "idea/idea.org"))
  ;;
  ;; (setq chatfile (yy-mm-dd-file (concat work-directory "chat/") "chat"))
  ;; (setq fefile (yy-mm-file (concat work-directory "fe/") "fe"))
  ;; (setq matsuo-lab-file (yy-mm-dd-file (concat work-directory "matsuo-lab-llm-compe/") "matsuo-lab-llm-compe"))
  ;; (setq org-capture-templates
 ;;    '(
 ;;      ;; タスク
 ;;      ("t" "task" entry (file memofile)
 ;;       "** TODO %? :todo: \n:PROPERTIES:\n:CREATED: %U\n:TAG: task \n:END:\n%i\n%a\n"  :empty-lines 1)
 ;;      ("l" "あとで読む" entry (file memofile)
 ;;           "** %? :later: \n:PROPERTIES:\n:CREATED: %U\n:TAG: later \n:END:\n%i\n%a\n"  :empty-lines 1)
 ;;      ("a" "Any Idea" entry (file memofile)
 ;;           "** %? :any: \n:PROPERTIES:\n:CREATED: %U\n:TAG: any \n:END:\n%i\n%a\n"  :empty-lines 1)
 ;;      ("i" "Tech memo" entry (file memofile)
 ;;           "** %? :tech: \n:PROPERTIES:\n:CREATED: %U\n:TAG: tech \n:END:\n%i\n%a\n"  :empty-lines 1)
 ;;      ;; ("m" "Memo" entry (file+headline memofile "Memo")
 ;;      ;;  "* %? :memo: \n  :PROPERTIES:\n  :CREATED: %U\n  :TAG: memo\n  :END:\n  %i\n  %a\n" :empty-lines 1)
 ;;      ("m" "Memo" entry (file memofile)
 ;;       "** %? :memo: \n:PROPERTIES:\n:CREATED: %U\n:TAG: memo \n:END:\n%i\n" :empty-lines 1 :tree-type day)
 ;;      ("e" "emacs" entry (file memofile)
 ;;           "** %? :memo: \n:PROPERTIES:\n:CREATED: %U\n:TAG: memo \n:END:\n%i\n%a\n" :empty-lines 1 :tree-type month)
 ;;      ("p" "Pepar" entry (file memofile)
 ;;           "** %? :pepar: \n:PROPERTIES:\n:CREATED: %U\n:TAG: pepar \n:END:\n%i\n%a\n" :empty-lines 1 :tree-type month)
 ;;      ;; ("m" "Memo" entry (file+olp+datetree datetreefile)
 ;;          ;;  "** %<%m-%d(%a) %H:%M>\n#+filetags: :memo: \n:PROPERTIES:\n:CREATED: %U\n:TAG: :memo: \n:END:\n%?\n%i\n%a\n" :empty-lines 1 :tree-type month)
 ;;      ("c" "chats" entry (file+headline chatfile "Chats")
 ;;       "** %? :chat: \n\n:PROPERTIES:\n:CREATED: %U\n:TAG: chat\n:END:\n%i\n" :empty-lines 1)
 ;;      ("f" "FE memo" entry (file fefile)
 ;;           "* %? :fe: \n:PROPERTIES:\n:CREATED: %U\n:TAG: fe \n:END:\n%i\n%a\n"  :empty-lines 1)
 ;;      )
 ;;    )

  )

;; org-agenda m で期限切れのタスクの一覧を見る
(defun my-org-agenda-skip-recent-tasks ()
  "30日未満のタスク、または CREATED がないタスクをスキップする。"
  (let ((created (org-entry-get nil "CREATED")))
    (if (and created
             (> (- (float-time)
                   (float-time
                    (org-time-string-to-timef created)))
                (* 30 24 60 60)))
        nil
      (or (outline-next-heading)
          (point-max)))))
(setq org-agenda-custom-commands
      '(("r" "Monthly task review"
         ((tags-todo "inbox"
                     ((org-agenda-overriding-header "=== Inbox ===")))

          (todo "TODO"
                ((org-agenda-overriding-header
                  "=== Older than 30 days ===")
                 (org-agenda-skip-function
                  #'my-org-agenda-skip-recent-tasks)))
          ;; ;; scheduled or deadlineが設定されてないもの
          ;; (todo "TODO"
          ;;       ((org-agenda-overriding-header
          ;;         "=== No schedule / deadline ===")
          ;;        (org-agenda-skip-function
          ;;         '(org-agenda-skip-entry-if
          ;;           'scheduled 'deadline))))
          ;;
          ;; (agenda ""
          ;;         ((org-agenda-overriding-header
          ;;           "=== Next 30 days ===")
          ;;          (org-agenda-span 30)
          ;;          (org-agenda-start-day "0d")))
          )
         ((org-agenda-files (list (my/get-task-file-path))))
         )
        )
      )


;; ------------- clock log --------------------------
;; #+BEGIN: clocklog :scope file :match "track"
;; #+END:
(defun my/org-clocklog--timestamp-parts (timestamp)
  "TIMESTAMP から (date time) を返す。"
  (let ((time (org-time-string-to-time timestamp)))
    (list
     (format-time-string "%Y-%m-%d %a" time)
     (format-time-string "%H:%M" time))))

(defun org-dblock-write:clocklog (params)
  "CLOCK エントリを一覧表示する Dynamic Block。

例:

#+BEGIN: clocklog
#+END:
"
  (let ((rows nil)
        (case-fold-search nil))
    (save-excursion
      (goto-char (point-min))

      ;; 完了済み CLOCK:
      ;; CLOCK: [2026-09-30 Wed 09:00]--[2026-09-30 Wed 10:30] =>  1:30
      (while
          (re-search-forward
           "^[ \t]*CLOCK: \\(\\[[^]]+\\]\\)--\\(\\[[^]]+\\]\\)[ \t]*=>[ \t]*\\([0-9]+:[0-9][0-9]\\)"
           nil t)
        (let* ((start (match-string-no-properties 1))
               (end (match-string-no-properties 2))
               (duration (match-string-no-properties 3))
               (pos (match-beginning 0))
               (start-parts (my/org-clocklog--timestamp-parts start))
               (end-parts (my/org-clocklog--timestamp-parts end))
               heading)

          ;; この CLOCK が属する見出しを取得
          (save-excursion
            (goto-char pos)
            (org-back-to-heading t)
            (setq heading
                  (org-get-heading t t t t)))

          (push
           (list
            heading
            (car start-parts)
            (cadr start-parts)
            (cadr end-parts)
            duration)
           rows))))

    (setq rows (nreverse rows))

    ;; Org table を出力
    (insert "| Task | Date | Clock in | Clock out | Duration |\n")
    (insert "|-\n")

    (dolist (row rows)
      (insert
       (format "| %s | %s | %s | %s | %s |\n"
               (nth 0 row)
               (nth 1 row)
               (nth 2 row)
               (nth 3 row)
               (nth 4 row))))

    (org-table-align)))

(defun my/org-insert-clocklog ()
  (interactive)
  (org-create-dblock '(:name "clocklog" :scope file :match "track")))
;; ------------- clock log --------------------------

(message "loaded local-conf.el")


;;; local-conf.el ends here
