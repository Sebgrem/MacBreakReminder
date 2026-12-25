#!/bin/zsh

# Rappel personnel de pause active, sans collecte ni enregistrement des frappes.
readonly CONFIG_PATH="${0:A:h}/timing.conf"
readonly ALERT_APP="${0:A:h}/mac-break-alert"
readonly STATE_PATH="${0:A:h}/timing-state"
readonly GLOBAL_STATE_PATH="${0:A:h}/global-state"
readonly WALK_START_PATH="${0:A:h}/walk-started"
readonly WALK_FINISH_PATH="${0:A:h}/walk-finished"
readonly WALK_CANCEL_PATH="${0:A:h}/walk-cancelled"
readonly WALK_TIMEOUT_PATH="${0:A:h}/walk-timeout"
readonly TAICHI_SNOOZE_PATH="${0:A:h}/taichi-snoozed"
readonly TAICHI_SNOOZE_SECONDS=60
readonly WALK_STATE_PATH="${0:A:h}/walk-state"
readonly ABSENCE_STATE_PATH="${0:A:h}/absence-state"
readonly ALERT_ABSENCE_DISMISS_PATH="${0:A:h}/alert-absence-dismiss"
readonly ALERT_SESSION_PATH="${0:A:h}/alert-session"
readonly RESET_ALL_PATH="${0:A:h}/reset-all"
readonly BREAK_TIMER_STATE_PATH="${0:A:h}/break-timer-enabled"
readonly RESTART_BREAK_TIMER_PATH="${0:A:h}/restart-break-timer"
readonly SKIP_STATE_PATH="${0:A:h}/skip-state"

integer active_seconds=0
integer seated_seconds=0
integer global_active_seconds=0
integer global_seconds=0
integer walking_active=0
integer walking_complete=0
integer walking_remaining=0
integer walking_total_seconds=0
integer walking_paused=0
integer walking_waiting_for_idle=0
integer walking_last_idle_milliseconds=-1
integer desk_absent=0
integer waiting_for_work=1
integer reminder_sent=0
integer alert_retry_at=0
integer break_timer_was_enabled=1
typeset current_alert_session=""
integer previous_tick=$(date +%s)
integer last_exercise_at=$previous_tick
integer skip_count=0

load_skip_state() {
  [[ -r "$SKIP_STATE_PATH" ]] || { write_skip_state; return; }
  read last_exercise_at skip_count < "$SKIP_STATE_PATH"
  if [[ "$last_exercise_at" != <-> || "$skip_count" != <-> ]]; then
    last_exercise_at=$previous_tick
    skip_count=0
    write_skip_state
  fi
}

write_skip_state() {
  local temporary_state="${SKIP_STATE_PATH}.tmp"
  print -r -- "$last_exercise_at $skip_count" > "$temporary_state" && mv "$temporary_state" "$SKIP_STATE_PATH"
}

idle_milliseconds() {
  local idle_nanoseconds
  idle_nanoseconds=$(ioreg -c IOHIDSystem 2>/dev/null | awk -F'= ' '/"HIDIdleTime"/ {gsub(/[^0-9]/, "", $2); print $2; exit}')
  [[ "$idle_nanoseconds" == <-> ]] || return 1
  print $((idle_nanoseconds / 1000000))
}

notify_desk_absence() {
  [[ "${TAICHI_POPUP:-0}" == 1 ]] && return
  "$ALERT_APP" --absence >/dev/null 2>&1 &
}

send_reminder() {
  rm -f "$WALK_START_PATH"
  rm -f "$WALK_FINISH_PATH"
  rm -f "$WALK_CANCEL_PATH"
  rm -f "$WALK_TIMEOUT_PATH"
  rm -f "$WALK_STATE_PATH"
  rm -f "$ALERT_ABSENCE_DISMISS_PATH"
  current_alert_session=$(uuidgen)
  print -r -- "$current_alert_session" > "$ALERT_SESSION_PATH"
  if [[ "${TAICHI_POPUP:-0}" == 1 ]]; then
    "$ALERT_APP" --taichi "$current_alert_session" >/dev/null 2>&1 &
    return
  fi
  "$ALERT_APP" "$WALK_DURATION_SECONDS" "$current_alert_session" "$last_exercise_at" "$skip_count" >/dev/null 2>&1 &
}

load_alert_session() {
  [[ -r "$ALERT_SESSION_PATH" ]] || return
  read current_alert_session < "$ALERT_SESSION_PATH"
}

consume_alert_signal() {
  local signal_path=$1
  [[ -f "$signal_path" ]] || return 1
  local signal_session
  read signal_session < "$signal_path"
  rm -f "$signal_path"
  [[ -n "$current_alert_session" && "$signal_session" == "$current_alert_session" ]]
}

clear_alert_session() {
  current_alert_session=""
  rm -f "$ALERT_SESSION_PATH"
}

reset_break_timer_state() {
  seated_seconds=0
  active_seconds=0
  walking_active=0
  walking_complete=0
  walking_remaining=0
  walking_total_seconds=0
  walking_paused=0
  walking_waiting_for_idle=0
  walking_last_idle_milliseconds=-1
  reminder_sent=0
  alert_retry_at=0
  waiting_for_work=1
  clear_alert_session
  rm -f "$WALK_START_PATH" "$WALK_FINISH_PATH" "$WALK_CANCEL_PATH" "$WALK_TIMEOUT_PATH"
}

write_timing_state() {
  local temporary_state="${STATE_PATH}.tmp"
  print -r -- "$seated_seconds $active_seconds $walking_remaining $walking_active $walking_complete $walking_total_seconds $global_seconds $global_active_seconds" > "$temporary_state" && mv "$temporary_state" "$STATE_PATH"
}

load_global_state() {
  [[ -r "$GLOBAL_STATE_PATH" ]] || return
  read global_seconds global_active_seconds < "$GLOBAL_STATE_PATH"
  [[ "$global_seconds" == <-> && "$global_active_seconds" == <-> ]] || {
    global_seconds=0
    global_active_seconds=0
  }
}

load_session_state() {
  [[ -r "$STATE_PATH" ]] || return
  local restored_seated restored_active restored_remaining restored_walking restored_complete restored_total restored_global restored_global_active
  read restored_seated restored_active restored_remaining restored_walking restored_complete restored_total restored_global restored_global_active < "$STATE_PATH"
  [[ "$restored_seated" == <-> && "$restored_active" == <-> && "$restored_walking" == 0 ]] || return
  seated_seconds=$restored_seated
  active_seconds=$restored_active
  (( seated_seconds > 0 )) && waiting_for_work=0
}

write_global_state() {
  (( global_active_seconds > global_seconds )) && global_active_seconds=$global_seconds
  local temporary_state="${GLOBAL_STATE_PATH}.tmp"
  print -r -- "$global_seconds $global_active_seconds" > "$temporary_state" && mv "$temporary_state" "$GLOBAL_STATE_PATH"
}

write_walk_state() {
  local temporary_state="${WALK_STATE_PATH}.tmp"
  local phase=inactive
  (( walking_active == 1 && walking_complete == 0 && walking_paused == 0 )) && phase=countdown
  (( walking_active == 1 && walking_complete == 0 && walking_paused == 1 )) && phase=paused
  (( walking_complete == 1 )) && phase=complete
  print -r -- "$phase $walking_remaining $walking_total_seconds" > "$temporary_state" && mv "$temporary_state" "$WALK_STATE_PATH"
}

load_absence_state() {
  [[ -r "$ABSENCE_STATE_PATH" ]] || return
  read desk_absent < "$ABSENCE_STATE_PATH"
  [[ "$desk_absent" == <-> ]] || desk_absent=0
}

write_absence_state() {
  local temporary_state="${ABSENCE_STATE_PATH}.tmp"
  print -r -- "$desk_absent" > "$temporary_state" && mv "$temporary_state" "$ABSENCE_STATE_PATH"
}

load_timings() {
  [[ -r "$CONFIG_PATH" ]] && source "$CONFIG_PATH"

  [[ "$POLL_SECONDS" == <-> && "$ACTIVE_TARGET_SECONDS" == <-> && "$NATURAL_PAUSE_SECONDS" == <-> && "$WALK_DURATION_SECONDS" == <-> && "$WALK_RESUME_IDLE_SECONDS" == <-> && "$ALERT_RETRY_SECONDS" == <-> && "$ALERT_TIMEOUT_RETRY_SECONDS" == <-> && "$DESK_ABSENCE_SECONDS" == <-> ]] || return 1
  (( POLL_SECONDS > 0 && ACTIVE_TARGET_SECONDS > 0 && NATURAL_PAUSE_SECONDS > 0 && WALK_DURATION_SECONDS > 0 && WALK_RESUME_IDLE_SECONDS > 0 && ALERT_RETRY_SECONDS > 0 && ALERT_TIMEOUT_RETRY_SECONDS > 0 && DESK_ABSENCE_SECONDS > NATURAL_PAUSE_SECONDS )) || return 1
}

load_global_state
load_session_state
load_absence_state
load_alert_session
load_skip_state
# Count the time since the last saved state (script restart, Mac asleep) as possible desk absence.
if [[ -f "$STATE_PATH" ]]; then
  saved_at=$(stat -f %m "$STATE_PATH" 2>/dev/null)
  [[ "$saved_at" == <-> ]] && (( saved_at < previous_tick )) && previous_tick=$saved_at
fi
touch "$BREAK_TIMER_STATE_PATH"

while true; do
  load_timings || {
    sleep $POLL_SECONDS
    continue
  }

  integer now=$(date +%s)
  integer elapsed=$((now - previous_tick))
  integer tick_gap=$elapsed
  previous_tick=$now
  (( elapsed != POLL_SECONDS )) && elapsed=$POLL_SECONDS
  integer session_reset=0
  integer break_timer_enabled=0
  [[ -f "$BREAK_TIMER_STATE_PATH" ]] && break_timer_enabled=1

  if [[ -f "$RESTART_BREAK_TIMER_PATH" ]]; then
    rm -f "$RESTART_BREAK_TIMER_PATH"
    touch "$BREAK_TIMER_STATE_PATH"
    print -n -- '' > "$ALERT_ABSENCE_DISMISS_PATH"
    reset_break_timer_state
    break_timer_enabled=1
    break_timer_was_enabled=1
  fi

  if (( break_timer_enabled == 1 )) && consume_alert_signal "$WALK_START_PATH"; then
    walking_active=1
    walking_complete=0
    walking_remaining=$WALK_DURATION_SECONDS
    walking_total_seconds=0
    walking_paused=0
    walking_waiting_for_idle=1
    walking_last_idle_milliseconds=-1
    alert_retry_at=0
  fi

  if (( break_timer_enabled == 1 )) && consume_alert_signal "$WALK_CANCEL_PATH"; then
    reminder_sent=0
    if (( skip_count < 3 && now >= last_exercise_at && now - last_exercise_at < 1800 )); then
      (( skip_count += 1 ))
      write_skip_state
      seated_seconds=0
      active_seconds=0
      waiting_for_work=1
      previous_tick=$now
      session_reset=1
      alert_retry_at=0
    else
      alert_retry_at=$now
    fi
    clear_alert_session
  fi

  if (( break_timer_enabled == 1 )) && consume_alert_signal "$WALK_TIMEOUT_PATH"; then
    reminder_sent=0
    alert_retry_at=$((now + ALERT_TIMEOUT_RETRY_SECONDS))
    clear_alert_session
  fi

  if (( break_timer_enabled == 1 )) && consume_alert_signal "$TAICHI_SNOOZE_PATH"; then
    reminder_sent=0
    alert_retry_at=$((now + TAICHI_SNOOZE_SECONDS))
    clear_alert_session
  fi

  if (( break_timer_enabled == 1 )) && consume_alert_signal "$WALK_FINISH_PATH"; then
    # The Tai Chi pop-up has no walk: its OK restarts the timer immediately.
    integer restart_now=$((walking_active == 0))
    if (( walking_complete == 1 )); then
      last_exercise_at=$now
      skip_count=0
      write_skip_state
    fi
    seated_seconds=0
    active_seconds=0
    walking_active=0
    walking_complete=0
    walking_remaining=0
    walking_total_seconds=0
    walking_paused=0
    walking_waiting_for_idle=0
    walking_last_idle_milliseconds=-1
    reminder_sent=0
    waiting_for_work=$((1 - restart_now))
    previous_tick=$now
    session_reset=1
    clear_alert_session
  fi

  if [[ -f "$RESET_ALL_PATH" ]]; then
    rm -f "$RESET_ALL_PATH"
    skip_count=0
    write_skip_state
    seated_seconds=0
    active_seconds=0
    global_seconds=0
    global_active_seconds=0
    walking_active=0
    walking_complete=0
    walking_remaining=0
    walking_total_seconds=0
    walking_paused=0
    walking_waiting_for_idle=0
    walking_last_idle_milliseconds=-1
    reminder_sent=0
    waiting_for_work=1
    previous_tick=$now
    session_reset=1
    clear_alert_session
  fi

  if (( break_timer_enabled == 0 )); then
    if (( reminder_sent == 1 || walking_active == 1 )) || [[ -n "$current_alert_session" ]]; then
      print -n -- '' > "$ALERT_ABSENCE_DISMISS_PATH"
    fi
    rm -f "$WALK_START_PATH" "$WALK_FINISH_PATH" "$WALK_CANCEL_PATH" "$WALK_TIMEOUT_PATH"
    if (( break_timer_was_enabled == 1 )); then
      walking_active=0
      walking_complete=0
      walking_remaining=0
      walking_total_seconds=0
      walking_paused=0
      walking_waiting_for_idle=0
      walking_last_idle_milliseconds=-1
      reminder_sent=0
      alert_retry_at=0
      clear_alert_session
    fi
  fi
  break_timer_was_enabled=$break_timer_enabled

  idle_milliseconds=$(idle_milliseconds) || {
    sleep $POLL_SECONDS
    continue
  }
  integer idle=$((idle_milliseconds / 1000))
  integer absence_seconds=$((idle - NATURAL_PAUSE_SECONDS))
  (( absence_seconds < 0 )) && absence_seconds=0
  # Waking from sleep resets the HID idle time: a long gap between ticks is an absence too.
  integer gap_absence=0
  if (( tick_gap >= DESK_ABSENCE_SECONDS && idle < tick_gap )); then
    gap_absence=1
    idle=$tick_gap
  fi

  if (( idle >= DESK_ABSENCE_SECONDS )); then
    if (( desk_absent == 0 )); then
      # An unanswered reminder remains due until an exercise or an explicit skip.
      if (( break_timer_enabled == 0 || seated_seconds < ACTIVE_TARGET_SECONDS )); then
        seated_seconds=0
        active_seconds=0
      fi
      waiting_for_work=1
      (( break_timer_enabled == 1 && gap_absence == 0 )) && notify_desk_absence
      if (( reminder_sent == 1 || walking_active == 1 )); then
        print -n -- '' > "$ALERT_ABSENCE_DISMISS_PATH"
        reminder_sent=0
        alert_retry_at=0
        clear_alert_session
      fi
      if (( walking_active == 1 )); then
        walking_active=0
        walking_complete=0
        walking_remaining=0
        walking_total_seconds=0
        walking_paused=0
        walking_waiting_for_idle=0
        walking_last_idle_milliseconds=-1
      else
        if (( global_seconds > absence_seconds )); then
          global_seconds=$((global_seconds - absence_seconds))
        else
          global_seconds=0
        fi
      fi
      desk_absent=1
    fi
  elif (( desk_absent == 1 )); then
    desk_absent=0
    waiting_for_work=1
    previous_tick=$now
    if (( break_timer_enabled == 1 && seated_seconds >= ACTIVE_TARGET_SECONDS )); then
      alert_retry_at=$now
    fi
  fi

  if (( walking_active == 1 )); then
    walking_paused=0
    if (( walking_waiting_for_idle == 1 )); then
      if (( walking_last_idle_milliseconds < 0 )); then
        walking_last_idle_milliseconds=$idle_milliseconds
      elif (( idle_milliseconds < walking_last_idle_milliseconds )); then
        walking_waiting_for_idle=0
        walking_paused=1
      else
        walking_last_idle_milliseconds=$idle_milliseconds
      fi
      if (( walking_complete == 0 )); then
        integer walking_increment=$elapsed
        (( walking_increment > walking_remaining )) && walking_increment=$walking_remaining
        walking_remaining=$((walking_remaining - walking_increment))
        walking_total_seconds=$((walking_total_seconds + walking_increment))
        (( walking_remaining == 0 )) && walking_complete=1
      else
        walking_total_seconds=$((walking_total_seconds + elapsed))
      fi
    elif (( idle < WALK_RESUME_IDLE_SECONDS )); then
      walking_paused=1
    elif (( walking_complete == 0 )); then
      local walking_increment=$elapsed
      (( walking_increment > walking_remaining )) && walking_increment=$walking_remaining
      walking_remaining=$((walking_remaining - walking_increment))
      walking_total_seconds=$((walking_total_seconds + walking_increment))
      (( walking_remaining == 0 )) && walking_complete=1
    else
      walking_total_seconds=$((walking_total_seconds + elapsed))
    fi
  fi

  if (( walking_active == 0 && session_reset == 0 && waiting_for_work == 1 && idle < NATURAL_PAUSE_SECONDS )); then
    waiting_for_work=0
    previous_tick=$now
  fi

  if (( walking_active == 0 && desk_absent == 0 && session_reset == 0 && waiting_for_work == 0 )); then
    global_seconds=$((global_seconds + elapsed))
    if (( idle < NATURAL_PAUSE_SECONDS )); then
      global_active_seconds=$((global_active_seconds + elapsed))
    fi
    if (( break_timer_enabled == 1 )); then
      seated_seconds=$((seated_seconds + elapsed))
      (( idle < NATURAL_PAUSE_SECONDS )) && active_seconds=$((active_seconds + elapsed))
    fi
  fi

  if (( break_timer_enabled == 1 && desk_absent == 0 && seated_seconds >= ACTIVE_TARGET_SECONDS && reminder_sent == 0 && (( alert_retry_at == 0 && idle >= NATURAL_PAUSE_SECONDS ) || (alert_retry_at > 0 && now >= alert_retry_at) ) )); then
    send_reminder
    reminder_sent=1
    alert_retry_at=0
  fi

  write_timing_state
  write_global_state
  write_walk_state
  write_absence_state
  sleep $POLL_SECONDS
done
