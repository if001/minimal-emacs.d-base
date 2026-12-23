;;; preview-markdown.el --- Preview Markdown with go-grip and xwidget -*- lexical-binding: t; -*-

;; Version: 0.1.0
;; Package-Requires: ((emacs "27.1"))
;; Keywords: markdown, tools, convenience

;;; Commentary:

;; Preview Markdown files in Emacs with a GitHub-like look.  Rendering
;; is done by go-grip (https://github.com/chrishrb/go-grip), and the
;; result is shown with xwidget-webkit.
;;
;; Commands:
;;   `preview-markdown'              Preview the current Markdown file.
;;   `preview-markdown-project-mode' Auto preview Markdown in a project.
;;   `preview-markdown-stop-current' Stop the current file's manual server.
;;   `preview-markdown-stop'         Stop every server.

;;; Code:

(require 'project)
(require 'subr-x)
(require 'url-util)

(declare-function xwidget-webkit-browse-url "xwidget" (url &optional new-session))

(defgroup preview-markdown nil
  "Preview Markdown with go-grip and xwidget."
  :group 'tools
  :prefix "preview-markdown-")

(defcustom preview-markdown-command "go-grip"
  "Command name or path for go-grip."
  :type 'string)

(defcustom preview-markdown-port 6419
  "Base port number for go-grip.
Each server uses this port or the next free port above it."
  :type 'integer)

(defcustom preview-markdown-port-search-limit 100
  "How many ports above `preview-markdown-port' to try."
  :type 'integer)

(defcustom preview-markdown-startup-delay 1.0
  "Seconds to wait after starting go-grip."
  :type 'number)

(defcustom preview-markdown-log-messages t
  "When non-nil, write preview status messages to `*Messages*'."
  :type 'boolean)

(defcustom preview-markdown-mode-line-text " MdPrev"
  "Lighter text for `preview-markdown-project-mode' without an icon."
  :type 'string)

(defcustom preview-markdown-mode-line-icon "nf-cod-markdown"
  "Nerd icon name for `preview-markdown-project-mode'.
Used when nerd-icons is loaded and Emacs is graphical.  The prefix
selects the nerd-icons function: nf-cod-, nf-md-, nf-oct-, nf-fa-
or nf-dev-."
  :type 'string)

(defconst preview-markdown--nerd-icons-functions
  '(("nf-cod-" . nerd-icons-codicon)
    ("nf-md-" . nerd-icons-mdicon)
    ("nf-oct-" . nerd-icons-octicon)
    ("nf-fa-" . nerd-icons-faicon)
    ("nf-dev-" . nerd-icons-devicon))
  "Map from nerd icon name prefixes to nerd-icons functions.")

(defvar preview-markdown--servers (make-hash-table :test 'equal)
  "Running go-grip servers.
Each key is (KIND . ROOT), where KIND is `manual' or `project' and
ROOT is the served directory.  Each value is a plist with :process,
:port and :file.")

(defvar preview-markdown--enabled-projects nil
  "Project roots where `preview-markdown-project-mode' is enabled.")

(defvar-local preview-markdown-project-mode nil)

;;;; Utilities

(defun preview-markdown--log (format-string &rest args)
  "Log FORMAT-STRING with ARGS when `preview-markdown-log-messages' is set."
  (when preview-markdown-log-messages
    (apply #'message (concat "[preview-markdown] " format-string) args)))

(defun preview-markdown--normalize-root (root)
  "Return ROOT as an absolute, true directory name."
  (file-name-as-directory (file-truename (expand-file-name root))))

(defun preview-markdown--markdown-file-p (file)
  "Return non-nil if FILE has a Markdown extension."
  (and file
       (string-match-p
        (rx "." (or "md" "markdown" "mdown" "mkd") string-end)
        (downcase file))))

(defun preview-markdown--current-markdown-file ()
  "Return the current buffer's Markdown file, or signal an error."
  (let ((file (buffer-file-name)))
    (unless file
      (user-error "Current buffer is not visiting a file"))
    (unless (preview-markdown--markdown-file-p file)
      (user-error "Current file is not a Markdown file: %s" file))
    (expand-file-name file)))

(defun preview-markdown--project-root-for-file (file)
  "Return the project root for FILE, or signal an error."
  (let* ((dir (file-name-directory (expand-file-name file)))
         (project (project-current nil dir)))
    (unless project
      (user-error "No project found for: %s" file))
    (preview-markdown--normalize-root (project-root project))))

(defun preview-markdown--file-dir-root (file)
  "Return FILE's directory, used as the server root for manual preview."
  (preview-markdown--normalize-root
   (file-name-directory (expand-file-name file))))

(defun preview-markdown--buffer-project-root (&optional buffer)
  "Return the project root of BUFFER, or nil."
  (with-current-buffer (or buffer (current-buffer))
    (ignore-errors
      (preview-markdown--project-root-for-file
       (or buffer-file-name default-directory)))))

(defun preview-markdown--relative-file (file root)
  "Return FILE relative to ROOT."
  (file-relative-name (file-truename (expand-file-name file)) root))

(defun preview-markdown--url (file root port)
  "Return the preview URL of FILE served from ROOT on PORT."
  (format "http://localhost:%d/%s"
          port
          (mapconcat #'url-hexify-string
                     (split-string (preview-markdown--relative-file file root)
                                   "/" t)
                     "/")))

(defun preview-markdown--browse (file root port)
  "Open the preview of FILE served from ROOT on PORT."
  (unless (fboundp 'xwidget-webkit-browse-url)
    (user-error "xwidget-webkit-browse-url is not available in this Emacs"))
  (let ((url (preview-markdown--url file root port)))
    (preview-markdown--log "browse %s" url)
    (xwidget-webkit-browse-url url t)))

;;;; Server state

(defun preview-markdown--server (key)
  "Return the server plist for KEY."
  (gethash key preview-markdown--servers))

(defun preview-markdown--set-server (key server)
  "Store SERVER under KEY."
  (puthash key server preview-markdown--servers))

(defun preview-markdown--clear-server (key)
  "Forget the server under KEY."
  (remhash key preview-markdown--servers))

(defun preview-markdown--server-live-p (server)
  "Return non-nil if SERVER's process is running."
  (let ((process (plist-get server :process)))
    (and process (process-live-p process))))

(defun preview-markdown--used-ports ()
  "Return the ports used by known servers."
  (let (ports)
    (maphash (lambda (_key server)
               (when-let ((port (plist-get server :port)))
                 (push port ports)))
             preview-markdown--servers)
    ports))

(defun preview-markdown--port-available-p (port)
  "Return non-nil if PORT can be bound on localhost."
  (condition-case nil
      (progn
        (delete-process
         (make-network-process :name "preview-markdown-port-check"
                               :server t
                               :host "localhost"
                               :service port
                               :noquery t))
        t)
    (error nil)))

(defun preview-markdown--next-port ()
  "Return a port not used by known servers or other processes."
  (let ((used (preview-markdown--used-ports))
        (last (+ preview-markdown-port preview-markdown-port-search-limit))
        (port preview-markdown-port))
    (while (and (<= port last)
                (or (memq port used)
                    (not (preview-markdown--port-available-p port))))
      (setq port (1+ port)))
    (when (> port last)
      (user-error "No free port in %d-%d" preview-markdown-port last))
    port))

;;;; Process management

(defun preview-markdown--process-output-tail (process)
  "Return the last part of PROCESS output."
  (when-let ((buffer (and process (process-buffer process))))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (string-trim
         (buffer-substring-no-properties
          (max (point-min) (- (point-max) 400))
          (point-max)))))))

(defun preview-markdown--ensure-process-running (process)
  "Wait briefly and signal an error if PROCESS has exited."
  (accept-process-output process preview-markdown-startup-delay)
  (unless (process-live-p process)
    (let* ((details (or (preview-markdown--process-output-tail process) ""))
           (text (if (string-empty-p details) "" (format ": %s" details))))
      (preview-markdown--log "go-grip failed to start%s" text)
      (user-error "go-grip failed to start%s" text))))

(defun preview-markdown--sentinel (key proc _event)
  "Forget the server under KEY when PROC exits."
  (let ((server (preview-markdown--server key)))
    (when (and server
               (eq proc (plist-get server :process))
               (memq (process-status proc) '(exit signal failed)))
      (preview-markdown--log
       "exited %s root=%s status=%s details=%s"
       (car key) (cdr key) (process-status proc)
       (or (preview-markdown--process-output-tail proc) ""))
      (preview-markdown--clear-server key))))

(defun preview-markdown--stop-server (key)
  "Stop the server under KEY."
  (when-let ((server (preview-markdown--server key)))
    (when (preview-markdown--server-live-p server)
      (preview-markdown--log "stop %s root=%s port=%s"
                             (car key) (cdr key) (plist-get server :port))
      (delete-process (plist-get server :process)))
    (preview-markdown--clear-server key)))

(defun preview-markdown--stop-all ()
  "Stop every server."
  (let (keys)
    (maphash (lambda (key _server) (push key keys)) preview-markdown--servers)
    (mapc #'preview-markdown--stop-server keys)))

(defun preview-markdown--ensure-server (key file source)
  "Return a running server for KEY, starting one for FILE if needed.
SOURCE is a label for logging."
  (unless (executable-find preview-markdown-command)
    (user-error "Could not find executable: %s" preview-markdown-command))
  (let* ((root (cdr key))
         (server (preview-markdown--server key))
         (relative (preview-markdown--relative-file file root)))
    (if (preview-markdown--server-live-p server)
        (progn
          (setq server (plist-put server :file (expand-file-name file)))
          (preview-markdown--set-server key server)
          (preview-markdown--log "reuse source=%s %s root=%s file=%s port=%d"
                                 source (car key) root relative
                                 (plist-get server :port)))
      (let* ((port (preview-markdown--next-port))
             (default-directory root)
             (process
              (make-process
               :name (format "preview-markdown-%d" port)
               :buffer (format "*preview-markdown:%d*" port)
               :command (list preview-markdown-command
                              "-b=false"
                              "-p" (number-to-string port)
                              ;; Pass a directory, not the file: go-grip
                              ;; serves a file argument's parent directory.
                              ".")
               :noquery t
               :sentinel (lambda (proc event)
                           (preview-markdown--sentinel key proc event)))))
        (setq server (list :process process
                           :port port
                           :file (expand-file-name file)))
        (preview-markdown--set-server key server)
        (preview-markdown--log "start source=%s %s root=%s file=%s port=%d"
                               source (car key) root relative port)
        (condition-case err
            (preview-markdown--ensure-process-running process)
          (error
           (preview-markdown--clear-server key)
           (signal (car err) (cdr err))))))
    server))

(defun preview-markdown--preview-file (file kind root source)
  "Preview FILE with the KIND server whose document root is ROOT.
KIND is `manual' or `project'.  SOURCE is a label for logging."
  (when-let ((buffer (find-buffer-visiting file)))
    (with-current-buffer buffer
      (when (buffer-modified-p)
        (save-buffer))))
  (let ((server (preview-markdown--ensure-server (cons kind root) file source)))
    (preview-markdown--browse file root (plist-get server :port))))

;;;; Project mode

(defun preview-markdown--project-enabled-p (file)
  "Return non-nil if FILE's project has project mode enabled."
  (when-let ((root (ignore-errors
                     (preview-markdown--project-root-for-file file))))
    (member root preview-markdown--enabled-projects)))

(defun preview-markdown--log-project-state ()
  "Log the enabled projects and their servers."
  (preview-markdown--log
   "enabled projects %s"
   (if preview-markdown--enabled-projects
       (mapconcat
        (lambda (root)
          (let ((server (preview-markdown--server (cons 'project root))))
            (format "%s=>%s" root (or (plist-get server :port) "-"))))
        (sort (copy-sequence preview-markdown--enabled-projects) #'string<)
        ", ")
     "<none>")))

(defun preview-markdown--mark-project-mode-active ()
  "Show project mode as enabled in the current buffer."
  (unless preview-markdown-project-mode
    (setq-local preview-markdown-project-mode t)
    (force-mode-line-update)))

(defun preview-markdown--deactivate-buffers (&optional root)
  "Show project mode as disabled in buffers of ROOT, or in all buffers."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and preview-markdown-project-mode
                 (or (null root)
                     (equal root (preview-markdown--buffer-project-root))))
        (setq-local preview-markdown-project-mode nil)
        (force-mode-line-update)))))

(defun preview-markdown--nerd-icons-function (name)
  "Return the nerd-icons function for icon NAME, or nil."
  (cdr (seq-find (lambda (entry) (string-prefix-p (car entry) name))
                 preview-markdown--nerd-icons-functions)))

(defun preview-markdown--mode-line-lighter ()
  "Return the lighter for `preview-markdown-project-mode'."
  (or (when (and (display-graphic-p) (featurep 'nerd-icons))
        (when-let ((fn (preview-markdown--nerd-icons-function
                        preview-markdown-mode-line-icon)))
          (when (fboundp fn)
            (ignore-errors
              (concat " " (funcall fn preview-markdown-mode-line-icon))))))
      preview-markdown-mode-line-text))

(defun preview-markdown--maybe-preview-buffer (buffer source)
  "Preview BUFFER if it is Markdown in an enabled project.
SOURCE is a label for logging."
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (when (and buffer-file-name
                 (preview-markdown--markdown-file-p buffer-file-name)
                 (preview-markdown--project-enabled-p buffer-file-name))
        (preview-markdown--log "%s preview file=%s" source buffer-file-name)
        (preview-markdown--mark-project-mode-active)
        (preview-markdown--preview-file
         buffer-file-name
         'project
         (preview-markdown--project-root-for-file buffer-file-name)
         source)))))

(defun preview-markdown--maybe-preview-window (object)
  "Preview the selected window's buffer.
OBJECT is a window or frame from `window-buffer-change-functions'."
  (let ((window (cond
                 ((window-live-p object) object)
                 ((frame-live-p object) (frame-selected-window object)))))
    (when (and (window-live-p window)
               (eq window (selected-window)))
      (preview-markdown--maybe-preview-buffer (window-buffer window)
                                              "window-buffer"))))

(defun preview-markdown--update-hook ()
  "Install the window hook only while a project is enabled."
  (if preview-markdown--enabled-projects
      (add-hook 'window-buffer-change-functions
                #'preview-markdown--maybe-preview-window)
    (remove-hook 'window-buffer-change-functions
                 #'preview-markdown--maybe-preview-window)))

;;;; Commands

;;;###autoload
(defun preview-markdown ()
  "Preview the current Markdown file.
The server's document root is the file's directory."
  (interactive)
  (let ((file (preview-markdown--current-markdown-file)))
    (preview-markdown--preview-file
     file 'manual (preview-markdown--file-dir-root file) "manual")))

;;;###autoload
(defun preview-markdown-stop-current ()
  "Stop the manual preview server for the current Markdown file."
  (interactive)
  (let* ((file (preview-markdown--current-markdown-file))
         (key (cons 'manual (preview-markdown--file-dir-root file))))
    (if (preview-markdown--server key)
        (preview-markdown--stop-server key)
      (message "No manual preview server for %s" (cdr key)))))

;;;###autoload
(defun preview-markdown-stop ()
  "Stop every go-grip server and disable all project previews."
  (interactive)
  (setq preview-markdown--enabled-projects nil)
  (preview-markdown--stop-all)
  (preview-markdown--deactivate-buffers)
  (preview-markdown--update-hook)
  (preview-markdown--log "disabled all previews"))

;;;###autoload
(define-minor-mode preview-markdown-project-mode
  "Auto preview Markdown files in the current project.
The setting applies to the whole project: disabling it in one buffer
disables it for every buffer of the project.  The server's document
root is the project root."
  :lighter (:eval (preview-markdown--mode-line-lighter))
  (let ((root (preview-markdown--buffer-project-root)))
    (unless root
      (setq preview-markdown-project-mode nil)
      (user-error "No project found for current buffer"))
    (if preview-markdown-project-mode
        (progn
          (add-to-list 'preview-markdown--enabled-projects root)
          (preview-markdown--update-hook)
          (preview-markdown--log "enable project mode root=%s" root)
          (when (and buffer-file-name
                     (preview-markdown--markdown-file-p buffer-file-name))
            (preview-markdown--preview-file
             buffer-file-name 'project root "project-mode"))
          (preview-markdown--log-project-state))
      (setq preview-markdown--enabled-projects
            (delete root preview-markdown--enabled-projects))
      (preview-markdown--stop-server (cons 'project root))
      (preview-markdown--deactivate-buffers root)
      (preview-markdown--update-hook)
      (preview-markdown--log "disable project mode root=%s" root)
      (preview-markdown--log-project-state))))

(defun preview-markdown-unload-function ()
  "Stop servers and remove hooks when the feature is unloaded."
  (preview-markdown-stop)
  nil)

(provide 'preview-markdown)

;;; preview-markdown.el ends here
