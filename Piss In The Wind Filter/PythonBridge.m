//
//  PythonBridge.m
//  Piss In The Wind Filter
//

#import "PythonBridge.h"
#import <Python.h>

NSString * const PythonBridgeErrorDomain = @"PythonBridgeErrorDomain";

static BOOL sStarted = NO;
static PyObject *sFiltersModule = NULL;

static NSError *PythonBridgeErrorFromCurrentException(void) {
    NSString *message = @"Unknown Python error";
    if (PyErr_Occurred()) {
        PyObject *type = NULL, *value = NULL, *traceback = NULL;
        PyErr_Fetch(&type, &value, &traceback);
        PyErr_NormalizeException(&type, &value, &traceback);
        if (value) {
            PyObject *str = PyObject_Str(value);
            if (str) {
                const char *cstr = PyUnicode_AsUTF8(str);
                if (cstr) {
                    message = [NSString stringWithUTF8String:cstr];
                }
                Py_DECREF(str);
            }
        }
        Py_XDECREF(type);
        Py_XDECREF(value);
        Py_XDECREF(traceback);
        PyErr_Clear();
    }
    return [NSError errorWithDomain:PythonBridgeErrorDomain
                                code:-1
                            userInfo:@{NSLocalizedDescriptionKey: message}];
}

@implementation PythonBridge

+ (BOOL)startWithError:(NSError **)error {
    if (sStarted) {
        return YES;
    }

    NSString *resourcePath = [[NSBundle mainBundle] resourcePath];
    NSString *pythonHome = [resourcePath stringByAppendingPathComponent:@"python"];
    NSString *stdlibPath = [pythonHome stringByAppendingPathComponent:@"lib/python3.13"];
    NSString *dynloadPath = [stdlibPath stringByAppendingPathComponent:@"lib-dynload"];
    // ios_filters.py is a loose resource file; Xcode's synchronized group
    // copies it straight into the bundle root (resourcePath), not into a
    // subfolder, so that's what goes on PYTHONPATH.
    NSString *appPath = resourcePath;
    NSString *appPackagesPath = [resourcePath stringByAppendingPathComponent:@"app_packages"];

    PyPreConfig preconfig;
    PyPreConfig_InitIsolatedConfig(&preconfig);
    preconfig.utf8_mode = 1;
    PyStatus status = Py_PreInitialize(&preconfig);
    if (PyStatus_Exception(status)) {
        if (error) {
            *error = [NSError errorWithDomain:PythonBridgeErrorDomain code:-2
                                      userInfo:@{NSLocalizedDescriptionKey: @"Python pre-initialization failed"}];
        }
        return NO;
    }

    PyConfig config;
    PyConfig_InitIsolatedConfig(&config);
    config.buffered_stdio = 0;
    config.write_bytecode = 0;
    config.install_signal_handlers = 1;
    config.site_import = 0;

    PyConfig_SetBytesString(&config, &config.home, pythonHome.UTF8String);

    // In isolated mode (use_environment = 0), pythonpath_env is ignored by
    // CPython's path calculator, so sys.path has to be built explicitly.
    config.module_search_paths_set = 1;
    for (NSString *path in @[stdlibPath, dynloadPath, appPath, appPackagesPath]) {
        wchar_t *wpath = Py_DecodeLocale(path.UTF8String, NULL);
        if (wpath) {
            PyWideStringList_Append(&config.module_search_paths, wpath);
            PyMem_RawFree(wpath);
        }
    }

    status = Py_InitializeFromConfig(&config);
    PyConfig_Clear(&config);

    if (PyStatus_Exception(status)) {
        if (error) {
            *error = [NSError errorWithDomain:PythonBridgeErrorDomain code:-3
                                      userInfo:@{NSLocalizedDescriptionKey: @"Python initialization failed"}];
        }
        return NO;
    }

    sFiltersModule = PyImport_ImportModule("ios_filters");
    if (!sFiltersModule) {
        NSError *pyError = PythonBridgeErrorFromCurrentException();
        // Release the GIL even on failure so we don't wedge the process.
        PyEval_SaveThread();
        if (error) {
            *error = pyError;
        }
        return NO;
    }

    sStarted = YES;
    // Detach the interpreter from this thread; PyGILState_Ensure/Release in
    // -applyFilter... will re-acquire it correctly regardless of which
    // thread/queue the call comes in on.
    PyEval_SaveThread();
    return YES;
}

+ (nullable NSData *)applyFilter:(NSString *)filterName
                              rgb:(NSData *)rgbData
                            width:(NSInteger)width
                           height:(NSInteger)height
                           params:(NSDictionary<NSString *, NSNumber *> *)params
                            error:(NSError **)error {
    if (!sStarted || !sFiltersModule) {
        if (error) {
            *error = [NSError errorWithDomain:PythonBridgeErrorDomain code:-4
                                      userInfo:@{NSLocalizedDescriptionKey: @"Python interpreter not started"}];
        }
        return nil;
    }

    NSData *__block resultData = nil;
    NSError *__block innerError = nil;

    PyGILState_STATE gstate = PyGILState_Ensure();

    PyObject *func = PyObject_GetAttrString(sFiltersModule, filterName.UTF8String);
    if (!func || !PyCallable_Check(func)) {
        Py_XDECREF(func);
        innerError = [NSError errorWithDomain:PythonBridgeErrorDomain code:-5
                                      userInfo:@{NSLocalizedDescriptionKey:
                                                     [NSString stringWithFormat:@"Unknown filter function %@", filterName]}];
    } else {
        PyObject *args = PyTuple_New(3);
        PyTuple_SetItem(args, 0, PyBytes_FromStringAndSize((const char *)rgbData.bytes, (Py_ssize_t)rgbData.length));
        PyTuple_SetItem(args, 1, PyLong_FromLong((long)width));
        PyTuple_SetItem(args, 2, PyLong_FromLong((long)height));

        PyObject *kwargs = PyDict_New();
        for (NSString *key in params) {
            PyObject *val = PyFloat_FromDouble(params[key].doubleValue);
            PyDict_SetItemString(kwargs, key.UTF8String, val);
            Py_DECREF(val);
        }

        PyObject *pyResult = PyObject_Call(func, args, kwargs);
        Py_DECREF(args);
        Py_DECREF(kwargs);
        Py_DECREF(func);

        if (!pyResult) {
            innerError = PythonBridgeErrorFromCurrentException();
        } else if (!PyBytes_Check(pyResult)) {
            innerError = [NSError errorWithDomain:PythonBridgeErrorDomain code:-6
                                          userInfo:@{NSLocalizedDescriptionKey: @"Filter did not return bytes"}];
            Py_DECREF(pyResult);
        } else {
            char *buf = NULL;
            Py_ssize_t len = 0;
            PyBytes_AsStringAndSize(pyResult, &buf, &len);
            resultData = [NSData dataWithBytes:buf length:(NSUInteger)len];
            Py_DECREF(pyResult);
        }
    }

    PyGILState_Release(gstate);

    if (!resultData && error) {
        *error = innerError;
    }
    return resultData;
}

@end
