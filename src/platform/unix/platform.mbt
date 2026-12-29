///|
pub fn platform() -> @ctx.Platform {
  {
    env: @env.get_env_var,
    now: @env.now,
    read: path => if exists(path) { Some(read_file(path)) } else { None },
    append: append_file,
  }
}
