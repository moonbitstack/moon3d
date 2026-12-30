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

///|
/// Combines two `RenderConfig` values using `@moonknob.Merge` precedence rules.
pub impl @moonknob.Mergeable for RenderConfig with fn merge_into(
  self,
  extra,
  m,
  prefix,
) {
  {
    msaa_samples: m.pick(
      @moonknob.Merge::scoped_name(prefix, "msaa_samples"),
      self.msaa_samples,
      Some(extra.msaa_samples),
    ),
    shadow_size: m.pick(
      @moonknob.Merge::scoped_name(prefix, "shadow_size"),
      self.shadow_size,
      Some(extra.shadow_size),
    ),
    reversed_z: m.pick(
      @moonknob.Merge::scoped_name(prefix, "reversed_z"),
      self.reversed_z,
      Some(extra.reversed_z),
    ),
    ao_enabled: m.pick(
      @moonknob.Merge::scoped_name(prefix, "ao_enabled"),
      self.ao_enabled,
      Some(extra.ao_enabled),
    ),
    taa_enabled: m.pick(
      @moonknob.Merge::scoped_name(prefix, "taa_enabled"),
      self.taa_enabled,
      Some(extra.taa_enabled),
    ),
    max_cluster_lights: m.pick(
      @moonknob.Merge::scoped_name(prefix, "max_cluster_lights"),
      self.max_cluster_lights,
      Some(extra.max_cluster_lights),
    ),
    tonemap: m.pick(
      @moonknob.Merge::scoped_name(prefix, "tonemap"),
      self.tonemap,
      Some(extra.tonemap),
    ),
  }
}

///|
/// Resolves a `RenderConfig` from `base` and `overrides` via `@moonknob.Merge`.
pub fn RenderConfig::resolve(
  base : RenderConfig,
  overrides : RenderConfig,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
) -> RenderConfig {
  let m = @moonknob.Merge::new(wins)
  m.combine(base, overrides, prefix="render")
}

///|
/// Builds a `RenderConfig` from a quality preset with optional explicit overrides resolved via `@moonknob.Merge`.
pub fn RenderConfig::from_preset(
  tier : RenderPreset,
  overrides? : RenderConfig,
) -> RenderConfig {
  let base = RenderConfig::preset(tier)
  match overrides {
    Some(o) => RenderConfig::resolve(base, o)
    None => base
  }
}
