/*
 Update/UpdateChannels.swift
 Overview

 Tells Sparkle which appcast channels to offer. Releases without a channel are
 offered to everyone; betas are published on the "beta" channel.
*/

import Defaults
import Sparkle

final class UpdateChannels: NSObject, SPUUpdaterDelegate {
    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        Defaults[.enableBetaUpdates] ? ["beta"] : []
    }
}
