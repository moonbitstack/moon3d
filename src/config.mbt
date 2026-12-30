// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Quality preset tier for `RenderConfig`.
#derive(Eq, @debug.Debug)
pub(all) enum RenderPreset {
  Low
  Medium
  High
  Ultra
}

///|
/// Declarative renderer policy configuration (preset < explicit overrides).
#derive(Eq, @debug.Debug)
pub(all) struct RenderConfig {
  msaa_samples : Int32
  shadow_size : Int32
  reversed_z : Bool
  ao_enabled : Bool
  taa_enabled : Bool
  max_cluster_lights : Int32
  tonemap : @post.ToneMapOperator
}

///|
/// Returns the baseline `RenderConfig` for a given quality preset.
pub fn RenderConfig::preset(tier : RenderPreset) -> RenderConfig {
  match tier {
    Low =>
      {
        msaa_samples: 1,
        shadow_size: 512,
        reversed_z: true,
        ao_enabled: false,
        taa_enabled: false,
        max_cluster_lights: 32,
        tonemap: @post.ToneMapOperator::Reinhard,
      }
    Medium =>
      {
        msaa_samples: 1,
        shadow_size: 1024,
        reversed_z: true,
        ao_enabled: false,
        taa_enabled: true,
        max_cluster_lights: 64,
        tonemap: @post.ToneMapOperator::AcesFilmic,
      }
    High =>
      {
        msaa_samples: 4,
        shadow_size: 2048,
        reversed_z: true,
        ao_enabled: true,
        taa_enabled: true,
        max_cluster_lights: 128,
        tonemap: @post.ToneMapOperator::AgX,
      }
    Ultra =>
      {
        msaa_samples: 4,
        shadow_size: 4096,
        reversed_z: true,
        ao_enabled: true,
        taa_enabled: true,
        max_cluster_lights: 256,
        tonemap: @post.ToneMapOperator::KhronosPbrNeutral,
      }
  }
}

///|
/// Merges optional explicit overrides on top of a baseline `RenderConfig`.
pub fn RenderConfig::merge(
  base : RenderConfig,
  msaa_samples? : Int32,
  shadow_size? : Int32,
  reversed_z? : Bool,
  ao_enabled? : Bool,
  taa_enabled? : Bool,
  max_cluster_lights? : Int32,
  tonemap? : @post.ToneMapOperator,
) -> RenderConfig {
  {
    msaa_samples: match msaa_samples {
      Some(v) => v
      None => base.msaa_samples
    },
    shadow_size: match shadow_size {
      Some(v) => v
      None => base.shadow_size
    },
    reversed_z: match reversed_z {
      Some(v) => v
      None => base.reversed_z
    },
    ao_enabled: match ao_enabled {
      Some(v) => v
      None => base.ao_enabled
    },
    taa_enabled: match taa_enabled {
      Some(v) => v
      None => base.taa_enabled
    },
    max_cluster_lights: match max_cluster_lights {
      Some(v) => v
      None => base.max_cluster_lights
    },
    tonemap: match tonemap {
      Some(v) => v
      None => base.tonemap
    },
  }
}
