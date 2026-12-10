fn main() {
    slint_build::compile("ui/app.slint").expect("Slint UI failed to compile");
    #[cfg(windows)]
    {
        let mut res = winres::WindowsResource::new();
        res.set_icon("assets/icon.ico");
        let _ = res.compile();
    }
}
