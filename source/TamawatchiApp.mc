import Toybox.Application;
import Toybox.Attention;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// (:glance)/(:background)-annotated code is all that gets loaded in those
// modes. Without the annotations the entire app must fit the glance memory
// limit, which small devices (e.g. Instinct, ~33 KB) can't hold.
(:glance, :background)
class TamawatchiApp extends Application.AppBase {
    var pet;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) as Void {
        System.println("Tamawatchi onStart");
        pet = StorageManager.hasPet() ? StorageManager.loadPet() : new Pet();
        applyCustomName(pet);
        pet.updateFromClock();
        StorageManager.savePet(pet);
        PetComplication.publish(pet);
    }

    // A non-empty custom name typed in the Garmin Connect app overrides the
    // in-app chosen name.
    function applyCustomName(p) as Void {
        try {
            var custom = Application.Properties.getValue("petName");
            if (custom != null && custom instanceof Lang.String && custom.length() > 0) {
                p.name = custom;
            }
        } catch (ex) {
        }
    }

    function onSettingsChanged() as Void {
        if (pet != null) {
            applyCustomName(pet);
            StorageManager.savePet(pet);
            PetComplication.publish(pet);
            WatchUi.requestUpdate();
        }
    }

    function onStop(state) as Void {
        System.println("Tamawatchi onStop");
        if (pet != null) {
            pet.updateFromClock();
            StorageManager.savePet(pet);
            PetComplication.publish(pet);
        }
    }

    function getInitialView() {
        System.println("Tamawatchi getInitialView");
        registerBackgroundEvents();
        if (pet == null) {
            pet = StorageManager.hasPet() ? StorageManager.loadPet() : new Pet();
        }
        var view = new TamawatchiView(pet);
        return [ view, new TamawatchiInputDelegate(view, pet) ];
    }

    // The background temporal event keeps the pet simulation and the watch-face
    // complication fresh while the app is closed. Registered from the
    // foreground entry points only; registration persists across app exits.
    function registerBackgroundEvents() as Void {
        try {
            Background.registerForTemporalEvent(new Time.Duration(900));
        } catch (ex) {
        }
    }

    function getServiceDelegate() {
        return [ new TamawatchiBackgroundService() ];
    }

    // The glance is the always-one-swipe-away ambient surface: it advances the
    // pet from the clock, persists it, and republishes the complication so the
    // value on the user's watch face stays fresh whenever the glance is shown.
    function getGlanceView() {
        registerBackgroundEvents();
        if (pet == null) {
            pet = StorageManager.hasPet() ? StorageManager.loadPet() : new Pet();
        }
        pet.updateFromClock();
        StorageManager.savePet(pet);
        PetComplication.publish(pet);
        return [ new TamawatchiGlanceView(pet) ];
    }

    function maybeNotify() as Void {
        if (pet == null || !pet.alive) {
            return;
        }

        var need = pet.primaryNeed();
        var messy = (need == "Messy" && pet.isMessy());
        if ((need == "Hungry" || need == "Needs play" || messy) && StorageManager.vibesEnabled()) {
            try {
                Attention.vibrate([ new Attention.VibeProfile(50, 120) ]);
            } catch (ex) {
            }
        }
    }
}

function getApp() as TamawatchiApp {
    return Application.getApp() as TamawatchiApp;
}

// Fires every ~15 minutes while the app is closed: advance the pet from the
// clock, persist it, and republish the complication so the watch face never
// shows stale wellbeing data.
(:background)
class TamawatchiBackgroundService extends System.ServiceDelegate {
    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        if (StorageManager.hasPet()) {
            var pet = StorageManager.loadPet();
            pet.updateFromClock();
            StorageManager.savePet(pet);
            PetComplication.publish(pet);
        }
        Background.exit(null);
    }
}
