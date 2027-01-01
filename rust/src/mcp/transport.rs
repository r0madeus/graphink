use anyhow::{Context, Result};
use std::io::{Read, Write};
use std::path::Path;
use std::sync::atomic::AtomicBool;
use std::time::Duration;

#[cfg(unix)]
mod unix_impl {
    use super::*;
    use std::io;
    use std::os::unix::fs::PermissionsExt;
    use std::os::unix::io::AsRawFd;
    use std::os::unix::net::{UnixListener, UnixStream};

    pub struct Conn(UnixStream);

    impl Conn {
        pub fn connect(endpoint: &Path) -> Result<Self> {
            let stream = UnixStream::connect(endpoint)
                .with_context(|| format!("Could not connect to Locus at {}", endpoint.display()))?;
            Ok(Conn(stream))
        }

        pub fn try_clone_conn(&self) -> io::Result<Self> {
            self.0.try_clone().map(Conn)
        }

        pub fn set_timeout(&self, timeout: Option<Duration>) -> io::Result<()> {
            self.0.set_read_timeout(timeout)
        }

        pub fn peer_is_same_user(&self) -> bool {
            #[cfg(any(target_os = "linux", target_os = "android"))]
            {
                let mut cred: libc::ucred = unsafe { std::mem::zeroed() };
                let mut len = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
                let rc = unsafe {
                    libc::getsockopt(
                        self.0.as_raw_fd(),
                        libc::SOL_SOCKET,
                        libc::SO_PEERCRED,
                        &mut cred as *mut libc::ucred as *mut libc::c_void,
                        &mut len,
                    )
                };
                if rc == 0 {
                    return cred.uid == unsafe { libc::geteuid() };
                }
            }
            true
        }
    }

    impl Read for Conn {
        fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
            self.0.read(buf)
        }
    }

    impl Write for Conn {
        fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
            self.0.write(buf)
        }

        fn flush(&mut self) -> io::Result<()> {
            self.0.flush()
        }
    }

    pub struct Listener {
        inner: UnixListener,
        endpoint: std::path::PathBuf,
    }

    impl Listener {
        pub fn bind(endpoint: &Path) -> Result<Self> {
            if endpoint.exists() {
                let _ = std::fs::remove_file(endpoint);
            }
            let inner = UnixListener::bind(endpoint)
                .with_context(|| format!("Failed to bind MCP socket: {}", endpoint.display()))?;
            let _ = std::fs::set_permissions(endpoint, std::fs::Permissions::from_mode(0o600));
            inner.set_nonblocking(true)?;
            Ok(Listener {
                inner,
                endpoint: endpoint.to_path_buf(),
            })
        }

        pub fn accept(&self, stop: &AtomicBool) -> io::Result<Option<Conn>> {
            if stop.load(std::sync::atomic::Ordering::SeqCst) {
                return Ok(None);
            }
            match self.inner.accept() {
                Ok((stream, _)) => Ok(Some(Conn(stream))),
                Err(err) if err.kind() == io::ErrorKind::WouldBlock => {
                    std::thread::sleep(Duration::from_millis(50));
                    Ok(None)
                }
                Err(err) if err.kind() == io::ErrorKind::Interrupted => Ok(None),
                Err(err) => Err(err),
            }
        }

        pub fn cleanup(&self) {
            let _ = std::fs::remove_file(&self.endpoint);
        }
    }

    pub fn protect_secret(data: &[u8]) -> Result<Vec<u8>> {
        Ok(data.to_vec())
    }

    pub fn unprotect_secret(data: &[u8]) -> Result<Vec<u8>> {
        Ok(data.to_vec())
    }
}

#[cfg(windows)]
mod windows_impl {
    use super::*;
    use std::ffi::c_void;
    use std::io;
    use std::ptr::{null, null_mut};
    use std::sync::Arc;
    use windows_sys::Win32::Foundation::{
        CloseHandle, GetLastError, LocalFree, ERROR_BROKEN_PIPE, ERROR_FILE_NOT_FOUND,
        ERROR_IO_PENDING, ERROR_NO_DATA, ERROR_PIPE_BUSY, ERROR_PIPE_CONNECTED,
        ERROR_PIPE_NOT_CONNECTED, FALSE, GENERIC_READ, GENERIC_WRITE, HANDLE, HLOCAL,
        INVALID_HANDLE_VALUE, TRUE, WAIT_OBJECT_0, WAIT_TIMEOUT,
    };
    use windows_sys::Win32::Security::Authorization::{
        ConvertSidToStringSidW, ConvertStringSecurityDescriptorToSecurityDescriptorW,
        SDDL_REVISION_1,
    };
    use windows_sys::Win32::Security::Cryptography::{
        CryptProtectData, CryptUnprotectData, CRYPTPROTECT_UI_FORBIDDEN, CRYPT_INTEGER_BLOB,
    };
    use windows_sys::Win32::Security::{
        GetTokenInformation, TokenUser, PSECURITY_DESCRIPTOR, SECURITY_ATTRIBUTES, TOKEN_QUERY,
        TOKEN_USER,
    };
    use windows_sys::Win32::Storage::FileSystem::{
        CreateFileW, FlushFileBuffers, ReadFile, WriteFile, FILE_FLAG_FIRST_PIPE_INSTANCE,
        FILE_FLAG_OVERLAPPED, OPEN_EXISTING, PIPE_ACCESS_DUPLEX,
    };
    use windows_sys::Win32::System::Pipes::{
        ConnectNamedPipe, CreateNamedPipeW, DisconnectNamedPipe, GetNamedPipeServerProcessId,
        WaitNamedPipeW, PIPE_READMODE_BYTE, PIPE_REJECT_REMOTE_CLIENTS, PIPE_TYPE_BYTE,
        PIPE_UNLIMITED_INSTANCES, PIPE_WAIT,
    };
    use windows_sys::Win32::System::Threading::{
        CreateEventW, GetCurrentProcess, OpenProcess, OpenProcessToken, QueryFullProcessImageNameW,
        WaitForSingleObject, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
    };
    use windows_sys::Win32::System::IO::{CancelIoEx, GetOverlappedResult, OVERLAPPED};

    fn wide(text: &str) -> Vec<u16> {
        text.encode_utf16().chain(std::iter::once(0)).collect()
    }

    fn last_error() -> io::Error {
        io::Error::last_os_error()
    }

    fn current_user_sid_string() -> io::Result<String> {
        unsafe {
            let mut token: HANDLE = null_mut();
            if OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token) == 0 {
                return Err(last_error());
            }
            let mut needed = 0u32;
            let _ = GetTokenInformation(token, TokenUser, null_mut(), 0, &mut needed);
            let mut buffer = vec![0u8; needed as usize];
            let ok = GetTokenInformation(
                token,
                TokenUser,
                buffer.as_mut_ptr() as *mut c_void,
                needed,
                &mut needed,
            );
            CloseHandle(token);
            if ok == 0 {
                return Err(last_error());
            }
            let token_user = &*(buffer.as_ptr() as *const TOKEN_USER);
            let sid = token_user.User.Sid;
            let mut sid_str_ptr: *mut u16 = null_mut();
            if ConvertSidToStringSidW(sid, &mut sid_str_ptr) == 0 {
                return Err(last_error());
            }
            let mut len = 0usize;
            while *sid_str_ptr.add(len) != 0 {
                len += 1;
            }
            let sid_string = String::from_utf16_lossy(std::slice::from_raw_parts(sid_str_ptr, len));
            LocalFree(sid_str_ptr as HLOCAL);
            Ok(sid_string)
        }
    }

    pub fn pipe_name(vault_id: &str) -> Result<String> {
        let sid = current_user_sid_string()
            .map_err(|err| anyhow::anyhow!("Failed to read Windows user SID: {err}"))?;
        let sid_hash = &crate::vault::store::sha256_hex(sid.as_bytes())[..16];
        Ok(format!(r"\\.\pipe\locus-mcp-{sid_hash}-{vault_id}"))
    }

    fn build_security_descriptor(sid_string: &str) -> io::Result<PSECURITY_DESCRIPTOR> {
        let sddl = format!("D:P(A;;GA;;;SY)(A;;GA;;;{sid_string})");
        let wide_sddl = wide(&sddl);
        let mut descriptor: PSECURITY_DESCRIPTOR = null_mut();
        let ok = unsafe {
            ConvertStringSecurityDescriptorToSecurityDescriptorW(
                wide_sddl.as_ptr(),
                SDDL_REVISION_1,
                &mut descriptor,
                null_mut(),
            )
        };
        if ok == 0 {
            return Err(last_error());
        }
        Ok(descriptor)
    }

    fn create_pipe_instance(
        name: &[u16],
        descriptor: PSECURITY_DESCRIPTOR,
        first: bool,
    ) -> io::Result<HANDLE> {
        let attributes = SECURITY_ATTRIBUTES {
            nLength: std::mem::size_of::<SECURITY_ATTRIBUTES>() as u32,
            lpSecurityDescriptor: descriptor,
            bInheritHandle: FALSE,
        };
        let mut open_mode = PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED;
        if first {
            open_mode |= FILE_FLAG_FIRST_PIPE_INSTANCE;
        }
        let pipe_mode =
            PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS;
        let handle = unsafe {
            CreateNamedPipeW(
                name.as_ptr(),
                open_mode,
                pipe_mode,
                PIPE_UNLIMITED_INSTANCES,
                64 * 1024,
                64 * 1024,
                0,
                &attributes,
            )
        };
        if handle == INVALID_HANDLE_VALUE || handle.is_null() {
            return Err(last_error());
        }
        Ok(handle)
    }

    struct PipeHandle {
        handle: HANDLE,
    }

    unsafe impl Send for PipeHandle {}
    unsafe impl Sync for PipeHandle {}

    impl Drop for PipeHandle {
        fn drop(&mut self) {
            unsafe {
                let _ = CloseHandle(self.handle);
            }
        }
    }

    #[derive(Clone)]
    pub struct Conn {
        inner: Arc<PipeHandle>,
        timeout: Arc<std::sync::Mutex<Option<Duration>>>,
    }

    unsafe impl Send for Conn {}
    unsafe impl Sync for Conn {}

    fn overlapped_io(
        handle: HANDLE,
        buf: &mut [u8],
        write: bool,
        timeout: Option<Duration>,
    ) -> io::Result<usize> {
        unsafe {
            let event = CreateEventW(null(), TRUE, FALSE, null());
            if event.is_null() {
                return Err(last_error());
            }
            let mut overlapped = OVERLAPPED {
                hEvent: event,
                ..Default::default()
            };
            let mut transferred = 0u32;
            let started_ok = if write {
                WriteFile(
                    handle,
                    buf.as_ptr(),
                    buf.len().min(u32::MAX as usize) as u32,
                    &mut transferred,
                    &mut overlapped,
                )
            } else {
                ReadFile(
                    handle,
                    buf.as_mut_ptr(),
                    buf.len().min(u32::MAX as usize) as u32,
                    &mut transferred,
                    &mut overlapped,
                )
            };
            let result = if started_ok != 0 {
                Ok(transferred as usize)
            } else {
                let err = GetLastError();
                if err == ERROR_IO_PENDING {
                    let wait_ms = timeout
                        .map(|d| d.as_millis().clamp(1, u32::MAX as u128) as u32)
                        .unwrap_or(u32::MAX);
                    let wait = WaitForSingleObject(event, wait_ms);
                    if wait == WAIT_OBJECT_0 {
                        let mut done = 0u32;
                        if GetOverlappedResult(handle, &overlapped, &mut done, FALSE) != 0 {
                            Ok(done as usize)
                        } else {
                            let finish_err = GetLastError();
                            if finish_err == ERROR_BROKEN_PIPE || finish_err == ERROR_NO_DATA {
                                Ok(0)
                            } else {
                                Err(io::Error::from_raw_os_error(finish_err as i32))
                            }
                        }
                    } else if wait == WAIT_TIMEOUT {
                        let _ = CancelIoEx(handle, &overlapped);
                        let mut done = 0u32;
                        let _ = GetOverlappedResult(handle, &overlapped, &mut done, TRUE);
                        Err(io::Error::new(
                            io::ErrorKind::TimedOut,
                            "pipe operation timed out",
                        ))
                    } else {
                        Err(last_error())
                    }
                } else if !write
                    && (err == ERROR_BROKEN_PIPE
                        || err == ERROR_PIPE_NOT_CONNECTED
                        || err == ERROR_NO_DATA)
                {
                    Ok(0)
                } else {
                    Err(io::Error::from_raw_os_error(err as i32))
                }
            };
            let _ = CloseHandle(event);
            result
        }
    }

    impl Conn {
        pub fn connect(endpoint: &Path) -> Result<Self> {
            let name = endpoint.to_string_lossy().to_string();
            let wide_name = wide(&name);
            let mut handle: HANDLE = INVALID_HANDLE_VALUE;
            for attempt in 0..5 {
                handle = unsafe {
                    CreateFileW(
                        wide_name.as_ptr(),
                        GENERIC_READ | GENERIC_WRITE,
                        0,
                        null(),
                        OPEN_EXISTING,
                        FILE_FLAG_OVERLAPPED,
                        null_mut(),
                    )
                };
                if handle != INVALID_HANDLE_VALUE && !handle.is_null() {
                    break;
                }
                let err = unsafe { GetLastError() };
                if err == ERROR_PIPE_BUSY {
                    unsafe {
                        WaitNamedPipeW(wide_name.as_ptr(), 2000);
                    }
                    continue;
                }
                if err == ERROR_FILE_NOT_FOUND || attempt == 4 {
                    return Err(io::Error::from_raw_os_error(err as i32)).with_context(|| {
                        format!(
                            "Could not connect to Locus at {name}. Is Locus open and Settings → AI Access enabled?"
                        )
                    });
                }
                std::thread::sleep(Duration::from_millis(200));
            }
            if handle == INVALID_HANDLE_VALUE || handle.is_null() {
                anyhow::bail!("Could not open Locus named pipe: {name}");
            }
            if !verify_server_process(handle) {
                unsafe {
                    CloseHandle(handle);
                }
                anyhow::bail!(
                    "Refusing to connect: named pipe server is not the Locus application ({name})"
                );
            }
            Ok(Conn {
                inner: Arc::new(PipeHandle { handle }),
                timeout: Arc::new(std::sync::Mutex::new(None)),
            })
        }

        pub fn try_clone_conn(&self) -> io::Result<Self> {
            Ok(self.clone())
        }

        pub fn set_timeout(&self, timeout: Option<Duration>) -> io::Result<()> {
            *self.timeout.lock().unwrap() = timeout;
            Ok(())
        }

        pub fn peer_is_same_user(&self) -> bool {
            true
        }
    }

    fn verify_server_process(handle: HANDLE) -> bool {
        if std::env::var("LOCUS_MCP_ALLOW_ANY_SERVER").as_deref() == Ok("1") {
            return true;
        }
        let mut pid = 0u32;
        if unsafe { GetNamedPipeServerProcessId(handle, &mut pid) } == 0 || pid == 0 {
            return false;
        }
        unsafe {
            let process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
            if process.is_null() {
                return false;
            }
            let mut buffer = vec![0u16; 32768];
            let mut len = buffer.len() as u32;
            let ok = QueryFullProcessImageNameW(
                process,
                PROCESS_NAME_WIN32,
                buffer.as_mut_ptr(),
                &mut len,
            );
            CloseHandle(process);
            if ok == 0 {
                return false;
            }
            let server_path = String::from_utf16_lossy(&buffer[..len as usize]);
            let expected = std::env::current_exe()
                .ok()
                .and_then(|exe| exe.parent().map(|dir| dir.join("locus.exe")));
            let Some(expected) = expected else {
                return true;
            };
            if !expected.exists() {
                // Shim installed on PATH separately from the app: fall back to
                // checking the server executable name.
                let name = server_path
                    .rsplit(['\\', '/'])
                    .next()
                    .unwrap_or("")
                    .to_lowercase();
                return name == "locus.exe" || name == "locus";
            }
            let expected_canon = std::fs::canonicalize(&expected).unwrap_or(expected);
            let server_canon = std::fs::canonicalize(&server_path)
                .unwrap_or_else(|_| std::path::PathBuf::from(&server_path));
            let expected_str = expected_canon.to_string_lossy().to_lowercase();
            let server_str = server_canon.to_string_lossy().to_lowercase();
            expected_str == server_str
        }
    }

    impl Read for Conn {
        fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
            let timeout = *self.timeout.lock().unwrap();
            overlapped_io(self.inner.handle, buf, false, timeout)
        }
    }

    impl Write for Conn {
        fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
            let mut write_buf = buf.to_vec();
            overlapped_io(
                self.inner.handle,
                &mut write_buf,
                true,
                Some(Duration::from_secs(30)),
            )
        }

        fn flush(&mut self) -> io::Result<()> {
            unsafe {
                FlushFileBuffers(self.inner.handle);
            }
            Ok(())
        }
    }

    pub struct Listener {
        name: Vec<u16>,
        descriptor: PSECURITY_DESCRIPTOR,
        first_handle: std::sync::Mutex<Option<HANDLE>>,
    }

    unsafe impl Send for Listener {}
    unsafe impl Sync for Listener {}

    impl Drop for Listener {
        fn drop(&mut self) {
            if let Some(handle) = self.first_handle.lock().unwrap().take() {
                unsafe {
                    let _ = CloseHandle(handle);
                }
            }
            unsafe {
                LocalFree(self.descriptor as HLOCAL);
            }
        }
    }

    impl Listener {
        pub fn bind(endpoint: &Path) -> Result<Self> {
            let name_string = endpoint.to_string_lossy().to_string();
            let sid = current_user_sid_string().map_err(|err| {
                anyhow::anyhow!("Failed to read Windows user SID for pipe ACL: {err}")
            })?;
            let descriptor = build_security_descriptor(&sid).map_err(|err| {
                anyhow::anyhow!("Failed to build pipe security descriptor: {err}")
            })?;
            let name = wide(&name_string);
            match create_pipe_instance(&name, descriptor, true) {
                Ok(handle) => Ok(Listener {
                    name,
                    descriptor,
                    first_handle: std::sync::Mutex::new(Some(handle)),
                }),
                Err(err) => {
                    unsafe {
                        LocalFree(descriptor as HLOCAL);
                    }
                    Err(err).with_context(|| {
                        format!(
                            "Failed to create Locus named pipe {name_string} (another process may already hold it)"
                        )
                    })
                }
            }
        }

        pub fn accept(&self, stop: &AtomicBool) -> io::Result<Option<Conn>> {
            if stop.load(std::sync::atomic::Ordering::SeqCst) {
                return Ok(None);
            }
            let handle = {
                let mut slot = self.first_handle.lock().unwrap();
                match slot.take() {
                    Some(handle) => handle,
                    None => create_pipe_instance(&self.name, self.descriptor, false)?,
                }
            };
            match connect_pipe(handle, stop) {
                Ok(Some(())) => Ok(Some(Conn {
                    inner: Arc::new(PipeHandle { handle }),
                    timeout: Arc::new(std::sync::Mutex::new(None)),
                })),
                Ok(None) => {
                    unsafe {
                        let _ = DisconnectNamedPipe(handle);
                        let _ = CloseHandle(handle);
                    }
                    Ok(None)
                }
                Err(err) => {
                    unsafe {
                        let _ = CloseHandle(handle);
                    }
                    Err(err)
                }
            }
        }

        pub fn cleanup(&self) {}
    }

    /// Waits for a client on [handle] with overlapped I/O, polling [stop] so
    /// disabling AI access never leaves a blocked accept thread behind.
    fn connect_pipe(handle: HANDLE, stop: &AtomicBool) -> io::Result<Option<()>> {
        unsafe {
            let event = CreateEventW(null(), TRUE, FALSE, null());
            if event.is_null() {
                return Err(last_error());
            }
            let result = (|| -> io::Result<Option<()>> {
                let mut overlapped = OVERLAPPED {
                    hEvent: event,
                    ..Default::default()
                };
                let ok = ConnectNamedPipe(handle, &mut overlapped);
                if ok != 0 {
                    return Ok(Some(()));
                }
                let err = GetLastError();
                if err == ERROR_PIPE_CONNECTED {
                    return Ok(Some(()));
                }
                if err != ERROR_IO_PENDING {
                    return Err(io::Error::from_raw_os_error(err as i32));
                }
                loop {
                    if stop.load(std::sync::atomic::Ordering::SeqCst) {
                        let _ = CancelIoEx(handle, &overlapped);
                        let mut done = 0u32;
                        let _ = GetOverlappedResult(handle, &overlapped, &mut done, TRUE);
                        return Ok(None);
                    }
                    let wait = WaitForSingleObject(event, 200);
                    if wait == WAIT_OBJECT_0 {
                        let mut done = 0u32;
                        if GetOverlappedResult(handle, &overlapped, &mut done, FALSE) != 0 {
                            return Ok(Some(()));
                        }
                        return Err(last_error());
                    }
                    if wait == WAIT_TIMEOUT {
                        continue;
                    }
                    return Err(last_error());
                }
            })();
            let _ = CloseHandle(event);
            result
        }
    }

    pub fn protect_secret(data: &[u8]) -> Result<Vec<u8>> {
        unsafe {
            let input = CRYPT_INTEGER_BLOB {
                cbData: data.len() as u32,
                pbData: data.as_ptr() as *mut u8,
            };
            let mut output = CRYPT_INTEGER_BLOB::default();
            let ok = CryptProtectData(
                &input,
                null(),
                null(),
                null(),
                null(),
                CRYPTPROTECT_UI_FORBIDDEN,
                &mut output,
            );
            if ok == 0 {
                anyhow::bail!("DPAPI CryptProtectData failed: {}", last_error());
            }
            let bytes = if output.pbData.is_null() || output.cbData == 0 {
                Vec::new()
            } else {
                std::slice::from_raw_parts(output.pbData, output.cbData as usize).to_vec()
            };
            LocalFree(output.pbData as HLOCAL);
            Ok(bytes)
        }
    }

    pub fn unprotect_secret(data: &[u8]) -> Result<Vec<u8>> {
        unsafe {
            let input = CRYPT_INTEGER_BLOB {
                cbData: data.len() as u32,
                pbData: data.as_ptr() as *mut u8,
            };
            let mut output = CRYPT_INTEGER_BLOB::default();
            let ok = CryptUnprotectData(
                &input,
                null_mut(),
                null(),
                null(),
                null(),
                CRYPTPROTECT_UI_FORBIDDEN,
                &mut output,
            );
            if ok == 0 {
                anyhow::bail!("DPAPI CryptUnprotectData failed: {}", last_error());
            }
            let bytes = if output.pbData.is_null() || output.cbData == 0 {
                Vec::new()
            } else {
                std::slice::from_raw_parts(output.pbData, output.cbData as usize).to_vec()
            };
            LocalFree(output.pbData as HLOCAL);
            Ok(bytes)
        }
    }
}

#[cfg(unix)]
pub use unix_impl::{protect_secret, unprotect_secret, Conn, Listener};

#[cfg(windows)]
pub use windows_impl::{pipe_name, protect_secret, unprotect_secret, Conn, Listener};
