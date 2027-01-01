{ lib, ... }:

let
  maxAllowedBars = 2000;

  isWs = c: c == " " || c == "\t" || c == "\n" || c == "\r";
  trim =
    s:
    let
      len = builtins.stringLength s;
    in
    if len == 0 then
      ""
    else if isWs (builtins.substring 0 1 s) then
      trim (builtins.substring 1 (len - 1) s)
    else if isWs (builtins.substring (len - 1) 1 s) then
      trim (builtins.substring 0 (len - 1) s)
    else
      s;

  digitMap = {
    "0" = 0;
    "1" = 1;
    "2" = 2;
    "3" = 3;
    "4" = 4;
    "5" = 5;
    "6" = 6;
    "7" = 7;
    "8" = 8;
    "9" = 9;
  };

  parsePosInt =
    raw:
    let
      s = trim raw;
      len = builtins.stringLength s;
      go =
        idx: acc:
        if idx >= len then
          acc
        else
          let
            c = builtins.substring idx 1 s;
            d = digitMap.${c} or null;
          in
          if d == null then
            null
          else if acc > 10000 then
            10001
          else
            go (idx + 1) (acc * 10 + d);
    in
    if len == 0 then null else go 0 0;

  pad2 = n: if n < 10 then "0" + builtins.toString n else builtins.toString n;

  formatDuration =
    secs:
    let
      s = if secs < 0 then 0 else secs;
      h = s / 3600;
      m = (s - h * 3600) / 60;
      r = s - (s / 60) * 60;
    in
    if h > 0 then builtins.toString h + ":" + pad2 m + ":" + pad2 r else pad2 m + ":" + pad2 r;

  removeAt =
    list: idx:
    let
      len = builtins.length list;
    in
    builtins.genList (i: builtins.elemAt list (if i < idx then i else i + 1)) (len - 1);

  replaceAt =
    list: idx: val:
    let
      len = builtins.length list;
    in
    builtins.genList (i: if i == idx then val else builtins.elemAt list i) len;

  takeFirst =
    n: list:
    let
      len = builtins.length list;
      k = if n < len then n else len;
    in
    builtins.genList (i: builtins.elemAt list i) k;

  # sliders may deliver floats depending on how the runtime converts JS numbers
  asInt = v: if builtins.isFloat v then builtins.floor v else v;

  sumList =
    list:
    let
      len = builtins.length list;
      go = i: acc: if i >= len then acc else go (i + 1) (acc + builtins.elemAt list i);
    in
    go 0 0;

  # index of the first entry whose cumulative weight exceeds r (0 <= r < sum weights)
  pickWeighted =
    weights: r:
    let
      last = builtins.length weights - 1;
      go =
        i: acc:
        let
          acc' = acc + builtins.elemAt weights i;
        in
        if i >= last || r < acc' then i else go (i + 1) acc';
    in
    go 0 0;

  defaultParams = startBar: endBar: {
    sizeBias = 0;
    focusStrength = 0;
    focusLow = startBar;
    focusHigh = endBar;
  };

  singlePool =
    startBar: n:
    builtins.genList (i: {
      l = startBar + i;
      r = startBar + i;
    }) n;

  # Integer weight of a section. All weights stay > 0, so every section is still reachable.
  sectionWeight =
    st: sec:
    let
      len = sec.r - sec.l + 1;
      m = st.maxLen;
      # sizeBias is in [-90, 90]; the weight runs linearly from 100 - b to 100 + b over len 1..m
      base = if m <= 1 then 100 else 100 * (m - 1) + st.sizeBias * (2 * (len - 1) - (m - 1));
      inFocus = sec.l <= st.focusHigh && sec.r >= st.focusLow;
      mult = if st.focusStrength > 0 && inFocus then 1 + st.focusStrength else 1;
    in
    base * mult;

  weightsFor = st: pool: map (sectionWeight st) pool;

  weightedPickEffect =
    Effects: weights: k:
    Effects.randomInt {
      min = 0;
      max = sumList weights - 1;
      onResult = r: st: k (pickWeighted weights r) st;
    };

  # 2-stufiges Attrset: done.${toString l}.${toString r} == true
  isDone =
    done: l: r:
    (done.${builtins.toString l} or { }).${builtins.toString r} or false;

  markDone =
    done: l: r:
    let
      lk = builtins.toString l;
      rk = builtins.toString r;
      row = done.${lk} or { };
    in
    done
    // {
      ${lk} = row // {
        ${rk} = true;
      };
    };

  formatSpan =
    seg:
    if seg.l == seg.r then
      "Takt " + builtins.toString seg.l
    else
      "Takte " + builtins.toString seg.l + " – " + builtins.toString seg.r;

  formatSpanFull =
    seg:
    let
      len = seg.r - seg.l + 1;
    in
    if len == 1 then
      "Takt " + builtins.toString seg.l + " (Einzeltakt)"
    else
      "Takte "
      + builtins.toString seg.l
      + " – "
      + builtins.toString seg.r
      + " ("
      + builtins.toString len
      + " Takte)";

  defaultSessionName =
    startBar: endBar: maxLen:
    let
      n = endBar - startBar + 1;
    in
    "Takte "
    + builtins.toString startBar
    + "–"
    + builtins.toString endBar
    + (if maxLen < n then " (max. " + builtins.toString maxLen + ")" else "");

  # Reiner Daten-Record für die Persistenz (keine Funktionen!)
  sessionFromState = st: {
    version = 1;
    id = st.activeSessionId;
    name = st.activeSessionName;
    inherit (st)
      phase
      startBar
      endBar
      maxLen
      limitMaxLen
      totalSections
      done
      doneCount
      maxLenDone
      available
      current
      recent
      undoHistory
      message
      elapsedSec
      sizeBias
      focusStrength
      focusLow
      focusHigh
      ;
  };

  syncActiveToSessions =
    st:
    if st.activeSessionId == null then
      st
    else
      let
        prevUpdated = (st.sessions.${st.activeSessionId} or { }).updatedAtMs or 0;
        rec_ = (sessionFromState st) // {
          updatedAtMs = prevUpdated;
        };
      in
      st
      // {
        sessions = st.sessions // {
          ${st.activeSessionId} = rec_;
        };
      };

  applySessionToState =
    st: sess:
    let
      startBar = sess.startBar or 1;
      endBar = sess.endBar or 16;
      n = endBar - startBar + 1;
      maxLen = sess.maxLen or n;
      totalSections = sess.totalSections or (maxLen * n - (maxLen * (maxLen - 1)) / 2);
      name = sess.name or (defaultSessionName startBar endBar maxLen);
      params = {
        sizeBias = sess.sizeBias or 0;
        focusStrength = sess.focusStrength or 0;
        focusLow = sess.focusLow or startBar;
        focusHigh = sess.focusHigh or endBar;
      };
    in
    st
    // {
      activeSessionId = sess.id;
      activeSessionName = name;
      phase = sess.phase or "playing";
      inherit
        startBar
        endBar
        maxLen
        totalSections
        ;
      done = sess.done or { };
      doneCount = sess.doneCount or 0;
      maxLenDone = sess.maxLenDone or 0;
      available = sess.available or [ ];
      current = sess.current or null;
      recent = sess.recent or [ ];
      undoHistory = sess.undoHistory or [ ];
      message = sess.message or "";
      elapsedSec = sess.elapsedSec or 0;
    }
    // params;

  clearActiveSession =
    st:
    st
    // {
      activeSessionId = null;
      activeSessionName = "";
      phase = "idle";
      done = { };
      doneCount = 0;
      maxLenDone = 0;
      available = [ ];
      current = null;
      recent = [ ];
      undoHistory = [ ];
      elapsedSec = 0;
      sessionElapsedSec = 0;
      timerRunning = false;
    };

  saveSessionEffect =
    Effects: sessionId: sess:
    Effects.Storage.set {
      key = "session:" + sessionId;
      value = builtins.removeAttrs sess [ "updatedAtMs" ];
      onResult =
        res: st:
        if (res.ok or false) && builtins.hasAttr sessionId st.sessions then
          {
            state = st // {
              sessions = st.sessions // {
                ${sessionId} = st.sessions.${sessionId} // {
                  updatedAtMs = res.updatedAtMs or (st.sessions.${sessionId}.updatedAtMs or 0);
                };
              };
            };
            effect = Effects.noop;
          }
        else
          {
            state = st // {
              storageStatus =
                if res.ok or false then
                  st.storageStatus
                else
                  "Speichern fehlgeschlagen: " + (res.error or "Unbekannter Fehler");
            };
            effect = Effects.noop;
          };
    };

  saveCurrentSessionEffect =
    Effects: st:
    if st.activeSessionId == null then
      Effects.noop
    else
      saveSessionEffect Effects st.activeSessionId (sessionFromState st);

  validateConfig =
    state:
    let
      s = parsePosInt state.startDraft;
      e = parsePosInt state.endDraft;
      m = parsePosInt state.maxLenDraft;
    in
    if s == null || s < 1 then
      { error = "Bitte eine gültige Start-Taktnummer (>= 1) eingeben."; }
    else if e == null || e < s then
      { error = "Der End-Takt muss größer oder gleich dem Start-Takt sein."; }
    else if (e - s + 1) > maxAllowedBars then
      { error = "Maximal " + builtins.toString maxAllowedBars + " Takte am Stück unterstützt."; }
    else if state.limitMaxLen && (m == null || m < 1) then
      { error = "Bitte eine gültige maximale Abschnittslänge (>= 1) eingeben."; }
    else
      let
        n = e - s + 1;
        effMaxLen = if state.limitMaxLen && m < n then m else n;
        totalSections = effMaxLen * n - (effMaxLen * (effMaxLen - 1)) / 2;
      in
      {
        error = null;
        startBar = s;
        endBar = e;
        maxLen = effMaxLen;
        inherit n totalSections;
      };

  buildFreshSessionState =
    {
      st,
      sessionId,
      sessionName,
      startBar,
      endBar,
      maxLen,
      limitMaxLen,
      totalSections,
      idx,
      params,
      elapsedSec ? 0,
    }:
    let
      n = endBar - startBar + 1;
      initAvail = singlePool startBar n;
      cur = builtins.elemAt initAvail idx;
      rem = removeAt initAvail idx;
      updated =
        st
        // {
          page = "practice";
          phase = "playing";
          launcherError = "";
          confirmDeleteId = null;
          activeSessionId = sessionId;
          activeSessionName = sessionName;
          inherit
            startBar
            endBar
            maxLen
            limitMaxLen
            totalSections
            elapsedSec
            ;
          sessionElapsedSec = 0;
          timerRunning = true;
          done = { };
          doneCount = 0;
          maxLenDone = 0;
          available = rem;
          current = cur;
          recent = [ ];
          undoHistory = [ ];
          message = "Los geht's! Spiele zuerst " + formatSpan cur + ".";
        }
        // params;
    in
    syncActiveToSessions updated;

  startNewSessionAction =
    Effects: state:
    let
      cfg = validateConfig state;
    in
    if cfg.error != null then
      {
        state = state // {
          launcherError = cfg.error;
        };
        effect = Effects.noop;
      }
    else
      let
        rawName = trim state.sessionNameDraft;
        sessionName =
          if rawName != "" then rawName else defaultSessionName cfg.startBar cfg.endBar cfg.maxLen;
        limitFlag = state.limitMaxLen;
      in
      {
        inherit state;
        effect = Effects.randomInt {
          min = 100000000;
          max = 2147483646;
          onResult =
            r: st:
            let
              baseId = "s-" + builtins.toString r;
              sessionId =
                if builtins.hasAttr baseId st.sessions then
                  baseId + "-" + builtins.toString (builtins.length (builtins.attrNames st.sessions))
                else
                  baseId;
              idx = if cfg.n == 1 then 0 else r - (r / cfg.n) * cfg.n;
              nextState =
                (buildFreshSessionState {
                  inherit
                    st
                    sessionId
                    sessionName
                    idx
                    ;
                  inherit (cfg)
                    startBar
                    endBar
                    maxLen
                    totalSections
                    ;
                  limitMaxLen = limitFlag;
                  params = defaultParams cfg.startBar cfg.endBar;
                })
                // {
                  sessionNameDraft = "";
                };
            in
            {
              state = nextState;
              effect = Effects.batch [
                (saveCurrentSessionEffect Effects nextState)
                (Effects.Storage.set {
                  key = "meta:activeSessionId";
                  value = sessionId;
                })
              ];
            };
        };
      };

  restartCurrentSessionAction =
    Effects: state:
    if state.activeSessionId == null then
      startNewSessionAction Effects state
    else
      let
        n = state.endBar - state.startBar + 1;
        applyRestart =
          idx: st:
          let
            nextState = buildFreshSessionState {
              inherit st idx;
              sessionId = st.activeSessionId;
              sessionName = st.activeSessionName;
              elapsedSec = st.elapsedSec or 0;
              params = {
                inherit (st)
                  sizeBias
                  focusStrength
                  focusLow
                  focusHigh
                  ;
              };
              inherit (st)
                startBar
                endBar
                maxLen
                limitMaxLen
                totalSections
                ;
            };
          in
          {
            state = nextState;
            effect = saveCurrentSessionEffect Effects nextState;
          };
      in
      if n <= 1 then
        applyRestart 0 state
      else
        {
          inherit state;
          effect = weightedPickEffect Effects (weightsFor state (singlePool state.startBar n)) applyRestart;
        };

  leavePracticeAction =
    Effects: state:
    let
      nextState = syncActiveToSessions (
        state
        // {
          page = "launcher";
        }
      );
    in
    {
      state = nextState;
      effect = saveCurrentSessionEffect Effects nextState;
    };

  toggleTimerAction =
    Effects: state:
    let
      nextRunning = !state.timerRunning;
      nextState = syncActiveToSessions (
        state
        // {
          timerRunning = nextRunning;
        }
      );
    in
    {
      state = nextState;
      effect = if nextRunning then Effects.noop else saveCurrentSessionEffect Effects nextState;
    };

  switchSessionAction =
    Effects: state: sessionId:
    if !(builtins.hasAttr sessionId state.sessions) then
      {
        inherit state;
        effect = Effects.noop;
      }
    else
      let
        sess = state.sessions.${sessionId};
        flushPrevious =
          if state.activeSessionId != null && state.activeSessionId != sessionId then
            [ (saveCurrentSessionEffect Effects (syncActiveToSessions state)) ]
          else
            [ ];
        restored = applySessionToState state sess;
        isPlaying = (sess.phase or "playing") == "playing";
        nextState = restored // {
          page = "practice";
          sessionElapsedSec = 0;
          timerRunning = isPlaying;
          confirmDeleteId = null;
          message =
            if (sess.message or "") != "" then
              sess.message
            else
              "Sitzung „" + (sess.name or sessionId) + "“ geladen.";
        };
      in
      {
        state = nextState;
        effect = Effects.batch (
          flushPrevious
          ++ [
            (Effects.Storage.set {
              key = "meta:activeSessionId";
              value = sessionId;
            })
          ]
        );
      };

  deleteSessionAction =
    Effects: state: sessionId:
    let
      nextSessions = builtins.removeAttrs state.sessions [ sessionId ];
      wasActive = state.activeSessionId == sessionId;
      base = state // {
        sessions = nextSessions;
        confirmDeleteId = null;
      };
      nextState =
        if wasActive then
          (clearActiveSession base)
          // {
            page = "launcher";
            message = "";
          }
        else
          base;
      removeEffects = [
        (Effects.Storage.remove { key = "session:" + sessionId; })
      ]
      ++ (if wasActive then [ (Effects.Storage.remove { key = "meta:activeSessionId"; }) ] else [ ]);
    in
    {
      state = nextState;
      effect = Effects.batch removeEffects;
    };

  completeCurrentAction =
    Effects: state:
    if state.phase != "playing" || state.current == null then
      {
        inherit state;
        effect = Effects.noop;
      }
    else
      let
        cur = state.current;
        l = cur.l;
        r = cur.r;
        curLen = r - l + 1;
        newDone = markDone state.done l r;
        newDoneCount = state.doneCount + 1;
        newMaxLenDone = if curLen > state.maxLenDone then curLen else state.maxLenDone;
        newRecent = takeFirst 6 ([ cur ] ++ state.recent);
        undoEntry = {
          inherit (state)
            current
            available
            done
            doneCount
            maxLenDone
            recent
            phase
            message
            ;
        };
        newUndo = takeFirst 20 ([ undoEntry ] ++ state.undoHistory);

        canLeft =
          (l - 1 >= state.startBar) && (curLen + 1 <= state.maxLen) && isDone newDone (l - 1) (r - 1);
        canRight =
          (r + 1 <= state.endBar) && (curLen + 1 <= state.maxLen) && isDone newDone (l + 1) (r + 1);

        unlocked =
          (
            if canLeft then
              [
                {
                  l = l - 1;
                  r = r;
                }
              ]
            else
              [ ]
          )
          ++ (
            if canRight then
              [
                {
                  l = l;
                  r = r + 1;
                }
              ]
            else
              [ ]
          );

        nextAvail = state.available ++ unlocked;
        availLen = builtins.length nextAvail;
        unlockInfo =
          let
            uLen = builtins.length unlocked;
          in
          if uLen == 0 then
            ""
          else if uLen == 1 then
            " Neu freigeschaltet: " + formatSpan (builtins.elemAt unlocked 0) + "."
          else
            " Neu freigeschaltet: "
            + formatSpan (builtins.elemAt unlocked 0)
            + " & "
            + formatSpan (builtins.elemAt unlocked 1)
            + ".";
      in
      if availLen == 0 then
        let
          nextState = syncActiveToSessions (
            state
            // {
              phase = "finished";
              timerRunning = false;
              current = null;
              available = [ ];
              done = newDone;
              doneCount = newDoneCount;
              maxLenDone = newMaxLenDone;
              recent = newRecent;
              undoHistory = newUndo;
              message =
                "Geschafft! Alle "
                + builtins.toString state.totalSections
                + " Abschnitte von Takt "
                + builtins.toString state.startBar
                + " bis "
                + builtins.toString state.endBar
                + " wurden geübt.";
            }
          );
        in
        {
          state = nextState;
          effect = saveCurrentSessionEffect Effects nextState;
        }
      else if availLen == 1 then
        let
          nextCur = builtins.elemAt nextAvail 0;
          nextState = syncActiveToSessions (
            state
            // {
              current = nextCur;
              available = [ ];
              done = newDone;
              doneCount = newDoneCount;
              maxLenDone = newMaxLenDone;
              recent = newRecent;
              undoHistory = newUndo;
              message = formatSpan cur + " erledigt." + unlockInfo;
            }
          );
        in
        {
          state = nextState;
          effect = saveCurrentSessionEffect Effects nextState;
        }
      else
        {
          inherit state;
          effect = weightedPickEffect Effects (weightsFor state nextAvail) (
            idx: st:
            let
              nextCur = builtins.elemAt nextAvail idx;
              remAvail = removeAt nextAvail idx;
              nextState = syncActiveToSessions (
                st
                // {
                  current = nextCur;
                  available = remAvail;
                  done = newDone;
                  doneCount = newDoneCount;
                  maxLenDone = newMaxLenDone;
                  recent = newRecent;
                  undoHistory = newUndo;
                  message = formatSpan cur + " erledigt." + unlockInfo;
                }
              );
            in
            {
              state = nextState;
              effect = saveCurrentSessionEffect Effects nextState;
            }
          );
        };

  skipCurrentAction =
    Effects: state:
    let
      availLen = builtins.length state.available;
    in
    if state.phase != "playing" || state.current == null || availLen == 0 then
      {
        state = state // {
          message = "Keine weiteren Abschnitte zum Überspringen im Pool.";
        };
        effect = Effects.noop;
      }
    else
      let
        undoEntry = {
          inherit (state)
            current
            available
            done
            doneCount
            maxLenDone
            recent
            phase
            message
            ;
        };
        newUndo = takeFirst 20 ([ undoEntry ] ++ state.undoHistory);
        applySwap =
          idx: st:
          let
            nextCur = builtins.elemAt st.available idx;
            nextAvail = replaceAt st.available idx st.current;
          in
          syncActiveToSessions (
            st
            // {
              current = nextCur;
              available = nextAvail;
              undoHistory = newUndo;
              message = formatSpan st.current + " vorerst übersprungen.";
            }
          );
      in
      if availLen == 1 then
        let
          nextState = applySwap 0 state;
        in
        {
          state = nextState;
          effect = saveCurrentSessionEffect Effects nextState;
        }
      else
        {
          inherit state;
          effect = weightedPickEffect Effects (weightsFor state state.available) (
            idx: st:
            let
              nextState = applySwap idx st;
            in
            {
              state = nextState;
              effect = saveCurrentSessionEffect Effects nextState;
            }
          );
        };

  undoAction =
    Effects: state:
    if builtins.length state.undoHistory == 0 then
      {
        inherit state;
        effect = Effects.noop;
      }
    else
      let
        prev = builtins.elemAt state.undoHistory 0;
        rest = removeAt state.undoHistory 0;
        nextState = syncActiveToSessions (
          state
          // prev
          // {
            undoHistory = rest;
            message = "Letzter Schritt rückgängig gemacht.";
          }
        );
      in
      {
        state = nextState;
        effect = saveCurrentSessionEffect Effects nextState;
      };
in
{
  meta = {
    name = "uebe-pyramide";
    title = "Übe-Pyramide";
    description = "Klavier-Übehelfer: Kombiniert zufällige Takte schrittweise zu längeren Abschnitten.";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ lomenzel ];
    author.name = lib.maintainers.lomenzel.name;
  };

  init =
    { flags, target, ... }:
    {
      state = {
        seed = 0;
        page = "launcher";
        phase = "idle";
        sessionNameDraft = "";
        startDraft = "1";
        endDraft = "16";
        limitMaxLen = false;
        maxLenDraft = "8";
        launcherError = "";
        storageStatus = "";
        confirmDeleteId = null;

        sessions = { };
        activeSessionId = null;
        activeSessionName = "";
        elapsedSec = 0;
        sessionElapsedSec = 0;
        timerRunning = false;
        sizeBias = 0;
        focusStrength = 0;
        focusLow = 1;
        focusHigh = 16;

        startBar = 1;
        endBar = 16;
        maxLen = 16;
        totalSections = 136;
        done = { };
        doneCount = 0;
        maxLenDone = 0;
        available = [ ];
        current = null;
        recent = [ ];
        undoHistory = [ ];
        message = "";
      };
      effect =
        { config, ... }:
        let
          Effects = config.Effects;
        in
        Effects.batch [
          (Effects.randomSeed (
            seed: st: {
              state = st // {
                inherit seed;
              };
              effect = Effects.noop;
            }
          ))
          (Effects.Storage.list {
            prefix = "session:";
            includeValues = true;
            onResult =
              res: st:
              if !(res.ok or false) then
                {
                  state = st // {
                    storageStatus = "Speicher konnte nicht geladen werden: " + (res.error or "Unbekannter Fehler");
                  };
                  effect = Effects.noop;
                }
              else
                let
                  loaded = builtins.listToAttrs (
                    builtins.filter (x: x != null) (
                      map (
                        entry:
                        let
                          val = entry.value or null;
                          id = lib.removePrefix "session:" entry.key;
                        in
                        if builtins.isAttrs val then
                          {
                            name = id;
                            value = val // {
                              inherit id;
                              updatedAtMs = entry.updatedAtMs or (val.updatedAtMs or 0);
                            };
                          }
                        else
                          null
                      ) (res.entries or [ ])
                    )
                  );
                in
                {
                  state = st // {
                    sessions = loaded;
                  };
                  # Chained so `st'.sessions` is populated even on async storage targets
                  effect = Effects.Storage.get {
                    key = "meta:activeSessionId";
                    onResult =
                      idRes: st':
                      if (idRes.ok or false) && (idRes.exists or false) && builtins.isString (idRes.value or null) then
                        let
                          sid = idRes.value;
                        in
                        if builtins.hasAttr sid st'.sessions then
                          let
                            sess = st'.sessions.${sid};
                            restored = applySessionToState st' sess;
                            openPractice = (sess.phase or "idle") == "playing";
                          in
                          {
                            state = restored // {
                              page = if openPractice then "practice" else "launcher";
                              sessionElapsedSec = 0;
                              timerRunning = openPractice;
                              message =
                                if (sess.message or "") != "" then
                                  sess.message
                                else
                                  "Sitzung „" + (sess.name or sid) + "“ wiederhergestellt.";
                            };
                            effect = Effects.noop;
                          }
                        else
                          {
                            state = st';
                            effect = Effects.noop;
                          }
                      else
                        {
                          state = st';
                          effect = Effects.noop;
                        };
                  };
                };
          })
        ];
    };

  reactive =
    { state, config, ... }:
    let
      inherit (config.UI)
        Text
        RowLayout
        TextField
        ColumnLayout
        Button
        CheckBox
        Page
        PageStack
        Slider
        RangeSlider
        Card
        Section
        Form
        Message
        ProgressBar
        Separator
        ;

      caption = s: Text { variant = "caption"; } s;
      fraction = done: total: if total > 0 then (done * 1.0) / total else 0.0;

      sortedSessions = builtins.sort (
        a: b:
        let
          ta = a.updatedAtMs or 0;
          tb = b.updatedAtMs or 0;
        in
        if ta != tb then ta > tb else a.id < b.id
      ) (builtins.attrValues state.sessions);

      otherSessions = builtins.filter (s: s.id != state.activeSessionId) sortedSessions;

      setState = patch: {
        state = state // patch;
        effect = config.Effects.noop;
      };

      presetBtn =
        label: s: e:
        Button {
          inherit label;
          kind = "flat";
          onClick = setState {
            startDraft = builtins.toString s;
            endDraft = builtins.toString e;
            launcherError = "";
          };
        };

      # ------------------------------------------------------------ launcher

      sessionCard =
        sess:
        let
          isCurrent = state.activeSessionId == sess.id;
          isConfirming = state.confirmDeleteId == sess.id;
          phase = sess.phase or "idle";
          doneCnt = sess.doneCount or 0;
          totalCnt = sess.totalSections or 0;
          sessElapsed = sess.elapsedSec or 0;
          statusTag =
            if phase == "finished" then
              "Fertig"
            else if isCurrent then
              "Aktiv"
            else
              "Pausiert";
          timeTag = if sessElapsed > 0 then " · " + formatDuration sessElapsed + " geübt" else "";
        in
        Card
          {
            title = sess.name or sess.id;
            subtitle =
              "Takte "
              + builtins.toString (sess.startBar or 1)
              + "–"
              + builtins.toString (sess.endBar or 1)
              + ", "
              + statusTag
              + timeTag;
          }
          [
            (ProgressBar { value = fraction doneCnt totalCnt; })
            (caption (builtins.toString doneCnt + " von " + builtins.toString totalCnt + " Abschnitten geübt"))
            (RowLayout (
              [
                (Button {
                  label =
                    if isCurrent then
                      "Fortsetzen"
                    else if phase == "finished" then
                      "Ansehen"
                    else
                      "Öffnen";
                  kind = if isCurrent then "primary" else "default";
                  onClick = switchSessionAction config.Effects state sess.id;
                })
              ]
              ++ (
                if isConfirming then
                  [
                    (Button {
                      label = "Endgültig löschen";
                      kind = "destructive";
                      icon = "edit-delete";
                      onClick = deleteSessionAction config.Effects state sess.id;
                    })
                    (Button {
                      label = "Abbrechen";
                      kind = "flat";
                      onClick = setState { confirmDeleteId = null; };
                    })
                  ]
                else
                  [
                    (Button {
                      label = "Löschen";
                      kind = "destructive";
                      icon = "edit-delete";
                      onClick = setState { confirmDeleteId = sess.id; };
                    })
                  ]
              )
            ))
          ];

      previewCfg = validateConfig state;

      previewMessage =
        if state.launcherError != "" then
          [
            (Message {
              kind = "error";
              text = state.launcherError;
            })
          ]
        else if previewCfg.error != null then
          [
            (Message {
              kind = "warning";
              text = previewCfg.error;
            })
          ]
        else
          [
            (caption (
              builtins.toString previewCfg.n
              + " Takte, insgesamt "
              + builtins.toString previewCfg.totalSections
              + " Abschnitte bis Länge "
              + builtins.toString previewCfg.maxLen
            ))
          ];

      launcherPage =
        Page
          {
            id = "launcher";
            title = "Übe-Pyramide";
          }
          (
            ColumnLayout (
              [
                (caption "Ein längerer Abschnitt wird erst freigeschaltet, wenn seine beiden direkten Teilabschnitte geübt sind. Geübte Abschnitte kommen nicht noch einmal vor.")
              ]
              ++ (
                if state.storageStatus != "" then
                  [
                    (Message {
                      kind = "warning";
                      text = state.storageStatus;
                    })
                  ]
                else
                  [ ]
              )
              ++ [
                (Section
                  {
                    title =
                      if sortedSessions == [ ] then
                        "Gespeicherte Sitzungen"
                      else
                        "Gespeicherte Sitzungen (" + builtins.toString (builtins.length sortedSessions) + ")";
                  }
                  (
                    if sortedSessions == [ ] then
                      [ (caption "Noch keine Sitzungen. Lege unten deine erste an.") ]
                    else
                      map sessionCard sortedSessions
                  )
                )
                (Separator { })
                (Section { title = "Neue Sitzung"; } (
                  [
                    (Form (
                      [
                        (TextField {
                          label = "Name (optional)";
                          value = state.sessionNameDraft;
                          placeholder = "z. B. Chopin Ballade Nr. 1";
                          onChange = newText: setState { sessionNameDraft = newText; };
                          onSubmit = _: startNewSessionAction config.Effects state;
                        })
                        (RowLayout { wrap = true; } [
                          (TextField {
                            label = "Von Takt";
                            value = state.startDraft;
                            placeholder = "1";
                            onChange =
                              newText:
                              setState {
                                startDraft = newText;
                                launcherError = "";
                              };
                            onSubmit = _: startNewSessionAction config.Effects state;
                          })
                          (TextField {
                            label = "Bis Takt";
                            value = state.endDraft;
                            placeholder = "200";
                            onChange =
                              newText:
                              setState {
                                endDraft = newText;
                                launcherError = "";
                              };
                            onSubmit = _: startNewSessionAction config.Effects state;
                          })
                        ])
                        (RowLayout { wrap = true; } [
                          (presetBtn "1–16" 1 16)
                          (presetBtn "1–32" 1 32)
                          (presetBtn "1–64" 1 64)
                          (presetBtn "1–200" 1 200)
                        ])
                        (CheckBox {
                          label = "Maximale Abschnittslänge begrenzen";
                          checked = state.limitMaxLen;
                          onToggle =
                            checked:
                            setState {
                              limitMaxLen = checked;
                              launcherError = "";
                            };
                        })
                      ]
                      ++ (
                        if state.limitMaxLen then
                          [
                            (TextField {
                              label = "Maximale Takte pro Abschnitt";
                              value = state.maxLenDraft;
                              placeholder = "8";
                              onChange =
                                newText:
                                setState {
                                  maxLenDraft = newText;
                                  launcherError = "";
                                };
                              onSubmit = _: startNewSessionAction config.Effects state;
                            })
                          ]
                        else
                          [ ]
                      )
                    ))
                  ]
                  ++ previewMessage
                  ++ [
                    (RowLayout { wrap = true; } (
                      [
                        (Button {
                          label = "Übung starten";
                          kind = "primary";
                          icon = "media-playback-start";
                          onClick = startNewSessionAction config.Effects state;
                        })
                      ]
                      ++ (
                        if state.activeSessionId != null && (state.phase == "playing" || state.phase == "finished") then
                          [
                            (Button {
                              label = "Zurück zu „${state.activeSessionName}“";
                              kind = "flat";
                              onClick = setState {
                                page = "practice";
                                timerRunning = state.phase == "playing";
                              };
                            })
                          ]
                        else
                          [ ]
                      )
                    ))
                  ]
                ))
              ]
            )
          );

      # ------------------------------------------------------------ practice

      poolSize = (builtins.length state.available) + (if state.current == null then 0 else 1);

      currentTitle =
        if state.phase == "finished" then
          "Alle Abschnitte geübt"
        else if state.current == null then
          "Kein Abschnitt aktiv"
        else
          formatSpanFull state.current;

      subpartsLabel =
        if state.current == null || state.current.l == state.current.r then
          ""
        else
          "Zusammengesetzt aus "
          + formatSpan {
            l = state.current.l;
            r = state.current.r - 1;
          }
          + " und "
          + formatSpan {
            l = state.current.l + 1;
            r = state.current.r;
          };

      recentText =
        if builtins.length state.recent == 0 then
          ""
        else
          "Zuletzt geübt: " + builtins.concatStringsSep ", " (map formatSpan state.recent);

      timeSummaryText =
        "Diese Sitzung: "
        + formatDuration state.sessionElapsedSec
        + " · Gesamt: "
        + formatDuration state.elapsedSec
        + (if state.phase == "playing" && !state.timerRunning then " (pausiert)" else "");

      updateParams =
        patch:
        let
          next = syncActiveToSessions (state // patch);
        in
        {
          state = next;
          effect = saveCurrentSessionEffect config.Effects next;
        };

      biasLabel =
        if state.sizeBias == 0 then
          "neutral"
        else if state.sizeBias > 0 then
          "länger bevorzugt (+" + builtins.toString state.sizeBias + ")"
        else
          "kürzer bevorzugt (" + builtins.toString state.sizeBias + ")";

      focusLabel =
        if state.focusStrength == 0 then
          "aus"
        else
          builtins.toString (1 + state.focusStrength) + "× wahrscheinlicher";

      learningControls =
        if state.activeSessionId == null then
          [ ]
        else
          [
            (Section { title = "Auswahl steuern"; } (
              [ (caption "Wirkt ab dem nächsten Abschnitt.") ]
              ++ (
                if state.maxLen > 1 then
                  [
                    (Slider {
                      label = "Abschnittslänge";
                      valueLabel = biasLabel;
                      from = -90;
                      to = 90;
                      stepSize = 1;
                      value = state.sizeBias;
                      onChange = v: updateParams { sizeBias = asInt v; };
                    })
                  ]
                else
                  [ ]
              )
              ++ (
                if state.endBar > state.startBar then
                  [
                    (RangeSlider {
                      label = "Fokus-Bereich";
                      valueLabel = "Takte " + builtins.toString state.focusLow + "–" + builtins.toString state.focusHigh;
                      from = state.startBar;
                      to = state.endBar;
                      stepSize = 1;
                      low = state.focusLow;
                      high = state.focusHigh;
                      onChange =
                        { low, high, ... }:
                        updateParams {
                          focusLow = asInt low;
                          focusHigh = asInt high;
                        };
                    })
                    (Slider {
                      label = "Fokus-Stärke";
                      valueLabel = focusLabel;
                      from = 0;
                      to = 100;
                      stepSize = 1;
                      value = state.focusStrength;
                      onChange = v: updateParams { focusStrength = asInt v; };
                    })
                  ]
                else
                  [ ]
              )
              ++ [
                (RowLayout [
                  (Button {
                    label = "Zurücksetzen";
                    kind = "flat";
                    icon = "edit-reset";
                    onClick = updateParams (defaultParams state.startBar state.endBar);
                  })
                ])
              ]
            ))
          ];

      practicePage =
        Page
          {
            id = "practice";
            title =
              (if state.activeSessionName != "" then state.activeSessionName else "Übe-Pyramide")
              + " (Takte "
              + builtins.toString state.startBar
              + "–"
              + builtins.toString state.endBar
              + ")";
            onBack = leavePracticeAction config.Effects state;
          }
          (
            ColumnLayout (
              [
                (Card { title = if state.phase == "finished" then "Geschafft" else "Jetzt üben"; } (
                  [ (Text { variant = "title"; } currentTitle) ]
                  ++ (if subpartsLabel == "" then [ ] else [ (caption subpartsLabel) ])
                  ++ [
                    (RowLayout { wrap = true; } (
                      (
                        if state.phase == "playing" then
                          [
                            (Button {
                              label = "Geschafft, weiter";
                              kind = "primary";
                              icon = "dialog-ok-apply";
                              onClick = completeCurrentAction config.Effects state;
                            })
                          ]
                          ++ (
                            if builtins.length state.available > 0 then
                              [
                                (Button {
                                  label = "Überspringen";
                                  icon = "media-skip-forward";
                                  onClick = skipCurrentAction config.Effects state;
                                })
                              ]
                            else
                              [ ]
                          )
                          ++ [
                            (Button {
                              label = if state.timerRunning then "Timer pausieren" else "Timer fortsetzen";
                              kind = "flat";
                              icon = if state.timerRunning then "media-playback-pause" else "media-playback-start";
                              onClick = toggleTimerAction config.Effects state;
                            })
                          ]
                        else
                          [ ]
                      )
                      ++ (
                        if builtins.length state.undoHistory > 0 then
                          [
                            (Button {
                              label = "Rückgängig";
                              kind = "flat";
                              icon = "edit-undo";
                              onClick = undoAction config.Effects state;
                            })
                          ]
                        else
                          [ ]
                      )
                    ))
                  ]
                ))
              ]
              ++ (
                if state.message != "" then
                  [
                    (Message {
                      kind = "info";
                      text = state.message;
                    })
                  ]
                else
                  [ ]
              )
              ++ [
                (Section { title = "Fortschritt"; } (
                  [
                    (ProgressBar { value = fraction state.doneCount state.totalSections; })
                    (caption timeSummaryText)
                    (caption (
                      builtins.toString state.doneCount
                      + " von "
                      + builtins.toString state.totalSections
                      + " Abschnitten geübt. Im Pool: "
                      + builtins.toString poolSize
                      + ". Längster geübter Abschnitt: "
                      + builtins.toString state.maxLenDone
                      + " Takte."
                    ))
                  ]
                  ++ (if recentText == "" then [ ] else [ (caption recentText) ])
                ))
              ]
              ++ learningControls
              ++ [
                (Section { title = "Sitzung"; } (
                  [
                    (RowLayout { wrap = true; } [
                      (Button {
                        label = "Neu starten";
                        kind = "flat";
                        icon = "view-refresh";
                        onClick = restartCurrentSessionAction config.Effects state;
                      })
                      (Button {
                        label = "Alle Sitzungen";
                        kind = "flat";
                        icon = "view-list-details";
                        onClick = leavePracticeAction config.Effects state;
                      })
                    ])
                  ]
                  ++ (
                    if otherSessions != [ ] then
                      [
                        (caption "Schnell wechseln zu:")
                        (RowLayout { wrap = true; } (
                          map (
                            s:
                            Button {
                              label =
                                (s.name or s.id)
                                + " ("
                                + builtins.toString (s.doneCount or 0)
                                + "/"
                                + builtins.toString (s.totalSections or 0)
                                + ")";
                              onClick = switchSessionAction config.Effects state s.id;
                            }
                          ) (takeFirst 4 otherSessions)
                        ))
                      ]
                    else
                      [ ]
                  )
                ))
              ]
            )
          );
    in
    {
      view = PageStack { activePage = state.page; } [
        launcherPage
        practicePage
      ];

      subscriptions = [
        # Hält gespeicherte Sitzungen über mehrere Fenster oder externe Dateisynchronisation aktuell
        (config.Sub.Storage.onChange {
          prefix = "session:";
          onChange =
            event: st:
            let
              id = lib.removePrefix "session:" event.key;
              isCurrent = st.activeSessionId == id;
            in
            if event.exists && builtins.isAttrs event.value then
              let
                sess = event.value // {
                  inherit id;
                  updatedAtMs = event.updatedAtMs or (event.value.updatedAtMs or 0);
                };
                withUpdatedList = st // {
                  sessions = st.sessions // {
                    ${id} = sess;
                  };
                };
              in
              {
                state =
                  if isCurrent then
                    (applySessionToState withUpdatedList sess)
                    // {
                      message = "Sitzung extern aktualisiert.";
                    }
                  else
                    withUpdatedList;
                effect = config.Effects.noop;
              }
            else
              let
                withRemoved = st // {
                  sessions = builtins.removeAttrs st.sessions [ id ];
                };
              in
              {
                state =
                  if isCurrent then
                    (clearActiveSession withRemoved)
                    // {
                      page = "launcher";
                      message = "Aktive Sitzung wurde extern gelöscht.";
                    }
                  else
                    withRemoved;
                effect = config.Effects.noop;
              };
        })
      ]
      ++ (
        if
          state.activeSessionId != null
          && state.page == "practice"
          && state.phase == "playing"
          && state.timerRunning
        then
          [
            (config.Sub.Time.every {
              intervalMs = 1000;
              onTick =
                _: st:
                let
                  elapsed = (st.elapsedSec or 0) + 1;
                  next = syncActiveToSessions (
                    st
                    // {
                      elapsedSec = elapsed;
                      sessionElapsedSec = (st.sessionElapsedSec or 0) + 1;
                    }
                  );
                  shouldSave = elapsed - (elapsed / 15) * 15 == 0;
                in
                {
                  state = next;
                  effect = if shouldSave then saveCurrentSessionEffect config.Effects next else config.Effects.noop;
                };
            })
          ]
        else
          [ ]
      );
    };
}
