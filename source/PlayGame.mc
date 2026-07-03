import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// The mini-game gradient backdrop is static, but the games redraw fast (the
// catch game ticks every 60 ms), so it's rendered once into an offscreen
// bitmap and blitted per frame instead of repainting the gradient strips.
module GameBackground {
    var cache = null;
    var built = false;

    function draw(dc as Dc, w as Number, h as Number) as Void {
        if (!built) {
            built = true;
            cache = build(w, h);
        }
        if (cache != null) {
            dc.drawBitmap(0, 0, cache);
        } else {
            paint(dc, w, h);
        }
    }

    function build(w as Number, h as Number) {
        try {
            var ref = Graphics.createBufferedBitmap({:width => w, :height => h});
            var bmp = ref.get();
            if (bmp == null) {
                return null;
            }
            paint(bmp.getDc(), w, h);
            return ref;
        } catch (ex) {
            // Not enough memory for an offscreen buffer on this device;
            // draw() falls back to painting the gradient directly.
            return null;
        }
    }

    // Vertical gradient from 0x0C192E (deep navy) to 0x22133D (dark purple).
    function paint(dc as Dc, w as Number, h as Number) as Void {
        var step = 2;
        for (var i = 0; i < h; i += step) {
            var frac = i.toFloat() / h.toFloat();
            var r = (0x0C + (0x22 - 0x0C) * frac).toNumber();
            var g = (0x19 + (0x13 - 0x19) * frac).toNumber();
            var b = (0x2E + (0x3D - 0x2E) * frac).toNumber();
            dc.setColor((r << 16) | (g << 8) | b, Graphics.COLOR_TRANSPARENT);
            var rectH = (i + step > h) ? (h - i) : step;
            dc.fillRectangle(0, i, w, rectH);
        }
    }
}

// Play launches one of several quick mini-games at random, so it stays fresh.
// Each game applies a happiness reward (scaled by score) via pet.playResult().

function randomInt(n as Number) as Number {
    var r = Math.rand();
    if (r < 0) { r = -r; }
    return r % n;
}

function pushRandomMiniGame(pet as Pet) as Void {
    var pick = randomInt(3);
    var view;
    var delegate;
    if (pick == 0) {
        view = new CatchGameView(pet);
        delegate = new MiniGameDelegate(view);
    } else if (pick == 1) {
        view = new ReflexGameView(pet);
        delegate = new MiniGameDelegate(view);
    } else {
        view = new MashGameView(pet);
        delegate = new MiniGameDelegate(view);
    }
    WatchUi.pushView(view, delegate, WatchUi.SLIDE_UP);
}

// Shared input delegate: a press attempts the game; once finished, a press exits.
class MiniGameDelegate extends WatchUi.BehaviorDelegate {
    var game;

    function initialize(gameRef) {
        BehaviorDelegate.initialize();
        game = gameRef;
    }

    function onSelect() as Boolean {
        if (game.done) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        } else {
            game.attempt();
        }
        return true;
    }

    function onTap(evt as ClickEvent) as Boolean {
        return onSelect();
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
}

// ── Game 1: Catch the ball ─────────────────────────────────────────────────
// A marker slides along a track; press while it's over the green target zone.
class CatchGameView extends WatchUi.View {
    var pet as Pet;
    var gameTimer;
    var pos = 0;
    var dir = 1;
    var speed = 4;
    var round = 0;
    var rounds = 5;
    var score = 0;
    var done = false;

    function initialize(model as Pet) {
        View.initialize();
        pet = model;
    }

    function onShow() as Void {
        if (gameTimer == null) {
            gameTimer = new Timer.Timer();
            gameTimer.start(method(:onGameTick), 60, true);
        }
    }

    function onHide() as Void {
        stop();
    }

    function stop() as Void {
        if (gameTimer != null) {
            gameTimer.stop();
            gameTimer = null;
        }
    }

    function onGameTick() as Void {
        if (done) { return; }
        pos += dir * speed;
        if (pos <= 0) { pos = 0; dir = 1; }
        if (pos >= 100) { pos = 100; dir = -1; }
        WatchUi.requestUpdate();
    }

    function attempt() as Void {
        if (done) { return; }
        if (pos >= 38 && pos <= 62) { score += 1; }
        round += 1;
        speed += 1;
        if (round >= rounds) { finish(); }
        WatchUi.requestUpdate();
    }

    function finish() as Void {
        done = true;
        stop();
        pet.playResult(score, rounds);
        StorageManager.savePet(pet);
        PetComplication.publish(pet);
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        GameBackground.draw(dc, w, h);
        if (done) {
            drawResult(dc, w, h, "Nice!", score + "/" + rounds);
            return;
        }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 16) / 100, Graphics.FONT_SMALL, "Catch the ball!", Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(0xCFE8FF, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 30) / 100, Graphics.FONT_TINY, "Round " + (round + 1) + "/" + rounds + "   Score " + score, Graphics.TEXT_JUSTIFY_CENTER);

        var trackX = (w * 15) / 100;
        var trackW = (w * 70) / 100;
        var trackY = h / 2 + 8;
        
        // Track background & border
        dc.setColor(0x152138, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(trackX, trackY, trackW, 10, 5);
        dc.setColor(0x24395E, Graphics.COLOR_TRANSPARENT);
        dc.drawRoundedRectangle(trackX, trackY, trackW, 10, 5);
        
        // Target green zone
        var zoneX = trackX + (trackW * 38) / 100;
        dc.setColor(0x4CD57D, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(zoneX, trackY, (trackW * 24) / 100, 10, 5);
        
        // Sliding ball
        var mx = trackX + (trackW * pos) / 100;
        dc.setColor(0xFF4B5C, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(mx, trackY + 5, 9);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(mx - 3, trackY + 2, 2);

        dc.setColor(0xCFE8FF, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 78) / 100, Graphics.FONT_TINY, "Press in the green!", Graphics.TEXT_JUSTIFY_CENTER);
    }
}

// ── Game 2: Reaction test ──────────────────────────────────────────────────
// Wait for the circle to turn green, then press as fast as you can.
class ReflexGameView extends WatchUi.View {
    var pet as Pet;
    var gameTimer;
    var round = 0;
    var rounds = 4;
    var score = 0;
    var green = false;
    var greenAt = 0;
    var result = "";
    var done = false;

    function initialize(model as Pet) {
        View.initialize();
        pet = model;
    }

    function onShow() as Void {
        if (gameTimer == null) {
            gameTimer = new Timer.Timer();
            gameTimer.start(method(:onGameTick), 50, true);
        }
        beginRound();
    }

    function onHide() as Void {
        stop();
    }

    function stop() as Void {
        if (gameTimer != null) {
            gameTimer.stop();
            gameTimer = null;
        }
    }

    function beginRound() as Void {
        if (round >= rounds) {
            finish();
            return;
        }
        green = false;
        greenAt = System.getTimer() + 700 + randomInt(2000);
        WatchUi.requestUpdate();
    }

    function onGameTick() as Void {
        if (done || green) { return; }
        if (System.getTimer() >= greenAt) {
            green = true;
            WatchUi.requestUpdate();
        }
    }

    function attempt() as Void {
        if (done) { return; }
        if (green) {
            score += 1;
            result = "Good!";
        } else {
            result = "Too early!";
        }
        round += 1;
        if (round >= rounds) {
            finish();
        } else {
            beginRound();
        }
        WatchUi.requestUpdate();
    }

    function finish() as Void {
        done = true;
        stop();
        pet.playResult(score, rounds);
        StorageManager.savePet(pet);
        PetComplication.publish(pet);
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        GameBackground.draw(dc, w, h);
        if (done) {
            drawResult(dc, w, h, "Sharp!", score + "/" + rounds);
            return;
        }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 15) / 100, Graphics.FONT_SMALL, "Reaction!", Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(0xCFE8FF, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 28) / 100, Graphics.FONT_TINY, "Round " + (round + 1) + "/" + rounds + "   Score " + score, Graphics.TEXT_JUSTIFY_CENTER);

        var radius = (w * 22) / 100;
        var cx = w / 2;
        var cy = h / 2 + 6;
        var color = green ? 0x4CD57D : 0xFF4B5C;
        var darkColor = green ? 0x1A472E : 0x5C1C24;

        // Outer glow circle
        dc.setColor(darkColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, radius + 4);
        
        // Inner main circle
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, radius);

        // Highlight ring on the edge
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, radius);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, Graphics.FONT_SMALL, green ? "TAP!" : "wait", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        if (!result.equals("")) {
            dc.setColor(0xFFDD55, Graphics.COLOR_TRANSPARENT);
            dc.drawText(w / 2, (h * 82) / 100, Graphics.FONT_TINY, result, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }
}

// ── Game 3: Button masher ──────────────────────────────────────────────────
// Tap as fast as you can before the timer runs out.
class MashGameView extends WatchUi.View {
    var pet as Pet;
    var gameTimer;
    var taps = 0;
    var endAt = 0;
    var done = false;
    const DURATION = 5000;

    function initialize(model as Pet) {
        View.initialize();
        pet = model;
    }

    function onShow() as Void {
        if (gameTimer == null) {
            endAt = System.getTimer() + DURATION;
            gameTimer = new Timer.Timer();
            gameTimer.start(method(:onGameTick), 100, true);
        }
    }

    function onHide() as Void {
        stop();
    }

    function stop() as Void {
        if (gameTimer != null) {
            gameTimer.stop();
            gameTimer = null;
        }
    }

    function onGameTick() as Void {
        if (done) { return; }
        if (System.getTimer() >= endAt) {
            finish();
        } else {
            WatchUi.requestUpdate();
        }
    }

    function attempt() as Void {
        if (done) { return; }
        taps += 1;
        WatchUi.requestUpdate();
    }

    function finish() as Void {
        done = true;
        stop();
        var score = taps / 6;
        if (score > 5) { score = 5; }
        pet.playResult(score, 5);
        StorageManager.savePet(pet);
        PetComplication.publish(pet);
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        GameBackground.draw(dc, w, h);
        if (done) {
            drawResult(dc, w, h, "Whew!", taps + " taps");
            return;
        }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 16) / 100, Graphics.FONT_SMALL, "Mash START!", Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(0xFFDD55, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h / 2 - 4, Graphics.FONT_NUMBER_MEDIUM, taps.format("%d"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Time remaining bar with dynamic colors
        var remain = endAt - System.getTimer();
        if (remain < 0) { remain = 0; }
        var barX = (w * 18) / 100;
        var barW = (w * 64) / 100;
        var barY = (h * 74) / 100;

        // Track background & border
        dc.setColor(0x152138, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(barX, barY, barW, 10, 5);
        dc.setColor(0x24395E, Graphics.COLOR_TRANSPARENT);
        dc.drawRoundedRectangle(barX, barY, barW, 10, 5);

        // Dynamic fill based on remaining time
        var fillW = (barW * remain) / DURATION;
        if (fillW > 0) {
            var color = 0x4CD57D; // Green
            var ratio = remain.toFloat() / DURATION.toFloat();
            if (ratio < 0.25) {
                color = 0xFF4B5C; // Red
            } else if (ratio < 0.50) {
                color = 0xFFE15D; // Yellow
            }
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(barX, barY, fillW, 10, 5);
        }
    }
}

// Shared end screen for all mini-games.
function drawResult(dc as Dc, w as Number, h as Number, title as String, value as String) as Void {
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    dc.drawText(w / 2, (h * 28) / 100, Graphics.FONT_SMALL, title, Graphics.TEXT_JUSTIFY_CENTER);
    dc.setColor(0xFFDD55, Graphics.COLOR_TRANSPARENT);
    dc.drawText(w / 2, (h * 46) / 100, Graphics.FONT_NUMBER_MEDIUM, value, Graphics.TEXT_JUSTIFY_CENTER);
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    dc.drawText(w / 2, (h * 72) / 100, Graphics.FONT_TINY, "Press to finish", Graphics.TEXT_JUSTIFY_CENTER);
}
