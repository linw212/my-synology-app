# Synology_File_Station_API_Guide

## 文档信息
- **来源**: 群晖官方文档
- **提取时间**: 2026-06-20 22:15:19

## 内容摘要
>                                    Synology File Station
>                                                     Official API
> 
> 
> 
> 
> THIS DOCUMENT CONTAINS PROPRIETARY TECHNICAL INFORMATION WHICH IS
> THE PROPERTY OF SYNOLOGY INCORPORATED AND SHALL NOT BE
> REPRODUCED, COPIED, OR USED AS THE BASIS FOR DESIGN, MANUFACTURING,
> OR SALE OF APPARATUS WITHOUT WRITTEN PERMISSION OF SYNOLOGY
> INCORPORATED
>                                                            Synology File Station Official API
> 
> 
> 
> 
>                                     Table of Contents
>     Chapter 1: Introduction                                                               1.1
> 
>     Chpater 2: Getting Started                                                            1.2
>         API Workflow                                                                    1.2.1
> 
>         Making Requests                                                                 1.2.2
>         Parsing Response                                                                1.2.3
> 
>         Common Error Codes                                                              1.2.4
> 
>         Working Example                                                                 1.2.5
>     Chpater 3: Base API                                                                   1.3
> 
>         SYNO.API.Info                                                                   1.3.1
>         SYNO.API.Auth                                                                   1.3.2
> 
>     Chpater 4: File Station API                                                           1.4
>         SYNO.FileStation.Info                                                           1.4.1
> 
>         SYNO.FileStation.List                                                           1.4.2
>         SYNO.FileStation.Search                                                         1.4.3
> 
>         SYNO.FileStation.VirtualFolder                                                  1.4.4
>         SYNO.FileStation.Favorite                                                       1.4.5
> 
>         SYNO.FileStation.Thumb                                                          1.4.6
> 
>         SYNO.FileStation.DirSize                                                        1.4.7
>         SYNO.FileStation.MD5                                                            1.4.8
> 
>         SYNO.FileStation.CheckPermission                                                1.4.9
>         SYNO.FileStation.Upload                                                       1.4.10
> 
>         SYNO.FileStation.Download                                                      1.4.11
>         SYNO.FileStation.Sharing                                                      1.4.12
>         SYNO.FileStation.CreateFolder                                                 1.4.13
> 
>         SYNO.FileStation.Rename                                                       1.4.14
>         SYNO.FileStation.CopyMove                                                     1.4.15
>         SYNO.FileStation.Delete                                                       1.4.16
>         SYNO.FileStation.Extract                                                      1.4.17
>         SYNO.FileStation.Compress                                                     1.4.18
> 
>         SYNO.FileStation.BackgroundTask                                               1.4.19
>     Appendix A: Release Notes                                                             1.5
> 
> 
> 
> 
> 1                                               Copyright © Synology Inc. All Rights Reserved.
>                                                                                Synology File Station Official API
> 
> 
> 
> 
> Chapter 1: Introduction
> This File Station Official API developer's guide explains how to expand your applications based on the APIs of
> File Station, allowing your applications to interact with files in DSM via HTTP/HTTPS requests and responses.
> 
> This document explains the structure and detailed specifications of various File Station APIs. "Chapter 2: Get
> Started" describes the basic guidelines on how to use these APIs, which we suggest reading all the way through
> before you jump into the API specifications. "Chapter 3: Base API" and "Chapter 4: File Station API" list all
> available APIs and related details.
> 
> 
> 
> 
> THIS DOCUMENT CONTAINS PROPRIETARY TECHNICAL INFORMATION WHICH IS THE PROPERTY OF
> SYNOLOGY INCORPORATED AND SHALL NOT BE REPRODUCED, COPIED, OR USED AS THE BASIS
> FOR DESIGN, MANUFACTURING, OR SALE OF APPARATUS WITHOUT WRITTEN PERMISSION OF
> SYNOLOGY INCORPORATED
> 
> 
> 
> Copyright
> Synology Inc. ® 2023 Synology Inc. All rights reserved.
> 
> No part of this publication may be reproduced, stored in a retrieval system, or transmitted, in any form or by any
> means, mechanical, electronic, photocopying, recording, or otherwise, without prior written permission of
> Synology Inc., with the following exceptions: Any person is hereby authorized to store documentation on a single
> computer for personal use only and to print copies of documentation for personal use provided that the
> documentation contains Synology's copyright notice.
> 

## 完整内容

                                   Synology File Station
                                                    Official API




THIS DOCUMENT CONTAINS PROPRIETARY TECHNICAL INFORMATION WHICH IS
THE PROPERTY OF SYNOLOGY INCORPORATED AND SHALL NOT BE
REPRODUCED, COPIED, OR USED AS THE BASIS FOR DESIGN, MANUFACTURING,
OR SALE OF APPARATUS WITHOUT WRITTEN PERMISSION OF SYNOLOGY
INCORPORATED
                                                           Synology File Station Official API




                                    Table of Contents
    Chapter 1: Introduction                                                               1.1

    Chpater 2: Getting Started                                                            1.2
        API Workflow                                                                    1.2.1

        Making Requests                                                                 1.2.2
        Parsing Response                                                                1.2.3

        Common Error Codes                                                              1.2.4

        Working Example                                                                 1.2.5
    Chpater 3: Base API                                                                   1.3

        SYNO.API.Info                                                                   1.3.1
        SYNO.API.Auth                                                                   1.3.2

    Chpater 4: File Station API                                                           1.4
        SYNO.FileStation.Info                                                           1.4.1

        SYNO.FileStation.List                                                           1.4.2
        SYNO.FileStation.Search                                                         1.4.3

        SYNO.FileStation.VirtualFolder                                                  1.4.4
        SYNO.FileStation.Favorite                                                       1.4.5

        SYNO.FileStation.Thumb                                                          1.4.6

        SYNO.FileStation.DirSize                                                        1.4.7
        SYNO.FileStation.MD5                                                            1.4.8

        SYNO.FileStation.CheckPermission                                                1.4.9
        SYNO.FileStation.Upload                                                       1.4.10

        SYNO.FileStation.Download                                                      1.4.11
        SYNO.FileStation.Sharing                                                      1.4.12
        SYNO.FileStation.CreateFolder                                                 1.4.13

        SYNO.FileStation.Rename                                                       1.4.14
        SYNO.FileStation.CopyMove                                                     1.4.15
        SYNO.FileStation.Delete                                                       1.4.16
        SYNO.FileStation.Extract                                                      1.4.17
        SYNO.FileStation.Compress                                                     1.4.18

        SYNO.FileStation.BackgroundTask                                               1.4.19
    Appendix A: Release Notes                                                             1.5




1                                               Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API




Chapter 1: Introduction
This File Station Official API developer's guide explains how to expand your applications based on the APIs of
File Station, allowing your applications to interact with files in DSM via HTTP/HTTPS requests and responses.

This document explains the structure and detailed specifications of various File Station APIs. "Chapter 2: Get
Started" describes the basic guidelines on how to use these APIs, which we suggest reading all the way through
before you jump into the API specifications. "Chapter 3: Base API" and "Chapter 4: File Station API" list all
available APIs and related details.




THIS DOCUMENT CONTAINS PROPRIETARY TECHNICAL INFORMATION WHICH IS THE PROPERTY OF
SYNOLOGY INCORPORATED AND SHALL NOT BE REPRODUCED, COPIED, OR USED AS THE BASIS
FOR DESIGN, MANUFACTURING, OR SALE OF APPARATUS WITHOUT WRITTEN PERMISSION OF
SYNOLOGY INCORPORATED



Copyright
Synology Inc. ® 2023 Synology Inc. All rights reserved.

No part of this publication may be reproduced, stored in a retrieval system, or transmitted, in any form or by any
means, mechanical, electronic, photocopying, recording, or otherwise, without prior written permission of
Synology Inc., with the following exceptions: Any person is hereby authorized to store documentation on a single
computer for personal use only and to print copies of documentation for personal use provided that the
documentation contains Synology's copyright notice.

The Synology logo is a trademark of Synology Inc.

No licenses, express or implied, are granted with respect to any of the technology described in this document.
Synology retains all intellectual property rights associated with the technology described in this document. This
document is intended to assist application developers to develop applications only for Synology-labeled
computers.

Every effort has been made to ensure that the information in this document is accurate. Synology is not
responsible for typographical errors.

Synology Inc. 9F., No.1, Yuandong Rd., New Taipei City 220632, Taiwan

Synology and the Synology logo are trademarks of Synology Inc., registered in the United States and other
countries.

Marvell is registered trademarks of Marvell Semiconductor, Inc. or its subsidiaries in the United States and other
countries.

Freescale is registered trademarks of Freescale. Intel and Atom is registered trademarks of Intel.

Semiconductor, Inc. or its subsidiaries in the United States and other countries.

Other products and company names mentioned herein are trademarks of their respective holders.




2                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                                  Synology File Station Official API


Even though Synology has reviewed this document, SYNOLOGY MAKES NO WARRANTY OR
REPRESENTATION, EITHER EXPRESS OR IMPLIED, WITH RESPECT TO THIS DOCUMENT, ITS QUALITY,
ACCURACY, MERCHANTABILITY, OR FITNESS FOR A PARTICULAR PURPOSE. AS A RESULT, THIS
DOCUMENT IS PROVIDED “AS IS,” AND YOU, THE READER, ARE ASSUMING THE ENTIRE RISK AS TO
ITS QUALITY AND ACCURACY. IN NO EVENT WILL SYNOLOGY BE LIABLE FOR DIRECT, INDIRECT,
SPECIAL, INCIDENTAL, OR CONSEQUENTIAL DAMAGES RESULTING FROM ANY DEFECT OR
INACCURACY IN THIS DOCUMENT, even if advised of the possibility of such damages.

THE WARRANTY AND REMEDIES SET FORTH ABOVE ARE EXCLUSIVE AND IN LIEU OF ALL OTHERS,
ORAL OR WRITTEN, EXPRESS OR IMPLIED. No Synology dealer, agent, or employee is authorized to make
any modification, extension, or addition to this warranty.

Some states do not allow the exclusion or limitation of implied warranties or liability for incidental or
consequential damages, so the above limitation or exclusion may not apply to you. This warranty gives you
specific legal rights, and you may also have other rights which vary from state to state.




3                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                            Synology File Station Official API




Chpater 2: Getting Started
Before making use of File Station APIs to develop your own applications, you need to have basic understanding
of API concepts and API procedures.

This chapter explains how to execute and complete API processes in the following five sections:

    API Workflow: Briefly introduces how to work with File Station APIs
    Making Requests: Elaborates on how to construct API requests
    Parsing Response: Describes how to parse response data
    Common Error Codes: Lists all common error codes that might be returned from all File Station APIs
    Working Example: Provides an example to request a file operation




4                                                                Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API




API Workflow
The following five-step and easy-to-follow workflow shows how to make your application interact with File Station
APIs.




Step 1: Retrieve API Information
First, your application needs to retrieve API information from the target DiskStation to know which APIs are
available for use on the target DiskStation. This information can be accessed simply through a request to
/webapi/query.cgi   with SYNO.API.Info API parameters. The information provided in the response contains
available API name, API method, API path and API version. Once you have all the information on hand, your
application can make further requests to all available APIs.


Step 2: Log in




5                                                                 Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API


In order to make your application interact with File Station, your application needs to log in with an account and
password first. The login process is simply making a request to SYNO.API.Auth API with the login method. If
successful, the API returns an authorized session ID. You should keep it and pass it on making other API
requests.


Step 3: Making API Requests
Once successfully logged in, your application can start to make requests to all available File Station APIs. In the
next section, "Making Requests", instructions on how to form a valid API request and how to decode response
information will be given.


Step 4: Log out
After finishing the steps above, your application can end the login session by making another request to
SYNO.API.Auth API with the logout method.




6                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API




Making Requests
There are five basic elements that are used to construct a valid request to any API.

      API name: Name of the API requested
      version: Version of the API requested
      path: path of the API. The path information can be retrieved by requesting SYNO.API.Info
      method: Method of the API requested
      _sid: Authorized session ID. Each API request should pass it, which is retrieved from the response of
       /webapi/auth.cgi , via either HTTP/HTTPS GET/POST method with _sid       argument. Otherwise, if you pass
      it within id value of cookie of HTTP/HTTPS header, this parameter can be ignored.

And the syntax for the request is as follows:

    GET /webapi/<CGI_PATH>?api=<API_NAME>&version=<VERSION>&method=<METHOD>[&<PARAMS>][&_sid=<SID>]



Here <PARAMS> represents the parameters for the requested method which is optional. Note all parameters need
to be escaped. Commas "," are replaced by slashes "\", and slashes "\" are replaced by double-slashes "\\",
because commas "," are used to separate multiple elements in a parameter. Password-relative parameters do
not need to be escaped including passwd or password parameter.

Please see the following example. If you want to make a request to the SYNO.API.Info API version 1 with the
query    method on your DiskStation whose address is http://myds.com:port (default ports for HTTP and HTTPS
are 5000 or 5001, respectively) for the list of all available API methods, the corresponding parameters are:

      API name: SYNO.API.Info
      version: 1
      path: query.cgi
      method: query
      params: query=all

And the request will look like this:

    http://myds.com:port/webapi/query.cgi?api=SYNO.API.Info&version=1&method=query&query=all



Note that an API's path and supported version information can be acquired by sending a request to
SYNO.API.Info. The location of SYNO.API.Info is fixed so that you can always request SYNO.API.Info with
/webapi/query.cgi .




7                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                                      Synology File Station Official API




Parsing Response
All API responses are encoded in the JSON format, and the JSON response contains elements as follows:

        Key              Value                                            Description

    success                              "true": the request finishes successfully; "false": the request fails with an
                      true/false
                                         error data.

    data               <JSON-Style       The data object contains all response information described in each
                      Object>            method.

    error              <JSON-Style       The data object contains error information when a request fails. The basic
                      Object>            elements are described in the next table.

The following describes the format of error information in error element.

        Key           Value                                           Description

                                   An error code will be returned when a request fails. There are two kinds of error
    code           Error
                                   codes: a common error code which is shared between all APIs; the other is a
                   Code
                                   specific API error code (described under the corresponding API spec).

                                   The array contains detailed error information of each file. Each element within
                    <JSON-         errors is a JSON-Style Object which contains an error code and other information,
    errors         Style           such as a file path or name.
                   Array>

                                   Note: When there is no detailed information, this error element will not respond.


Example 1
Respond an invalid request to get information of File Station without a method parameter.

Request:

    http://myds.com:port/webapi/entryFilStation/info.cgi?api=SYNO.FileStation.Info&version=2&method=get



Failed Response:

    {
         "success": false,
         "error": {
              "code": 101
         }
    }




Example 2
Respond an invalid request with an illegal path to create a folder.

Request:

    http://myds.com:port/webapi/FilStation/info.cgi?api=SYNO.FileStation.CreateFolder&method=create&version=1&
    folder_path=%2Ftest&name=%3A




8                                                                        Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API


Failed Response:

    {
        "success": false,
        "error": {
            "code": 1100,
            "errors": [
                {
                     "code": 418,
                     "path": "/test/:"
                }
            ]
        }
    }




Example 3
Respond a successful request to get information from File Station.

Request:

    http://myds.com:port/webapi/FilStation/info.cgi?api=SYNO.FileStation.Info&version=2&method=get



Success Response:

    {
        "success": true,
        "data": {
            "is_manager": true,
            "hostname": "DS",
            "support_sharing": true,
            "support_virtual": "cifs,iso"
        }
    }



Note that to demonstrate examples with clarity, only the data object is included in the response examples given in
the following sections.




9                                                                 Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API




Common Error Codes
The codes listed below are common error codes of wrong parameters or failed login for all WebAPIs.

       Code                                                 Description

     100           Unknown error

     101           No parameter of API, method or version

     102           The requested API does not exist

     103           The requested method does not exist

     104           The requested version does not support the functionality

     105           The logged in session does not have permission

     106           Session timeout

     107           Session interrupted by duplicate login

     119           SID not found

The codes listed below are common error codes of file operations for all File Station APIs.




10                                                                Copyright © Synology Inc. All Rights Reserved.
                                                                           Synology File Station Official API


       Code                                            Description

     400      Invalid parameter of file operation

     401      Unknown error of file operation

     402      System is too busy

     403      Invalid user does this file operation

     404      Invalid group does this file operation

     405      Invalid user and group does this file operation

     406      Can't get user/group information from the account server

     407      Operation not permitted

     408      No such file or directory

     409      Non-supported file system

     410      Failed to connect internet-based file system (e.g., CIFS)

     411      Read-only file system

     412      Filename too long in the non-encrypted file system

     413      Filename too long in the encrypted file system

     414      File already exists

     415      Disk quota exceeded

     416      No space left on device

     417      Input/output error

     418      Illegal name or path

     419      Illegal file name

     420      Illegal file name on FAT file system

     421      Device or resource busy

     599      No such task of the file operation




11                                                              Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API




Working Example
The following demonstrates a working example for requesting a file operation from the DiskStation. To implement
this example, simply replace the DiskStation address used in the example (myds.com:port) with your DiskStation
address and paste the URL to a browser. Then the JSON response will show up in a response page.


Step 1: Retrieve API Information
In order to make API requests, you should first request to /webapi/query.cgi with SYNO.API.Info to get the
SYNO.API.Auth API information for logging in and FileStation API info for file operations.

Request:

  http://myds.com:port/webapi/query.cgi?api=SYNO.API.Info&version=1&method=query&
  query=SYNO.API.Auth,SYNO.FileStation



Response:

  {
      "data": {
           "SYNO.API.Auth": {
                "path": "auth.cgi",
                "minVersion": 1,
                "maxVersion": 3
           },
           "SYNO.FileStation.List": {
                "path": "FileStation/file_share.cgi",
                "minVersion": 1,
                "maxVersion": 1
           }
      },
      "success": true
  }




Step 2: Login
After the SYNO.API.Auth path and supported version information are returned, you can log in a FileStation
session by requesting SYNO.API.Auth API version 3 located at /webapi/auth.cgi .

Request:

  http://myds.com:port/webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=login&account=admin&
  passwd=12345&session=FileStation&format=cookie



Response:

  {
      "data": {
           "sid": "ohOCjwhHhwghw"
      },
      "success": true
  }




12                                                                 Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API


Step 3: Request a File Station API
After a session is logged in, you can continue to call the method of listing shared folder in SYNO.FileStation.List.
The cgi path and version are provided in the response of Step 1, and the list of all tasks can be requested by
excluding the offset and limit parameters.

Request:

  http://myds.com:port/webapi/FileStation/file_share.cgi?api=SYNO.FileStation.List&version=1&
  method=list_share



Response:

  {
      "data": {
           "offset": 0,
           "shares": [
                {
                     "isdir": true,
                     "name": "video",
                     "path": "/video"
                },
                {
                     "isdir": true,
                     "name": "photo",
                     "path": "/photo"
                }
           ],
           "total": 2
      },
      "success": true
  }



From the response list, it can be observed that there are two shared folders in File Station. Let's say you're
interested in the shared folder "photo" and want to know more details about it, you can make another request to
the getinfo method. In this request, you will need to add the parameter additional=real_path,owner,time for
the method to request detailed objects and transfer them in response.

Request:

  http://myds.com:5000/webapi/FileStation/file_share.cgi?api=SYNO.FileStation.List&version=1&
  method=getinfo&path=%2Fphoto&additional=real_path,owner,time,perm



Response:




13                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API


  {
      "data": {
           "files": [
               {
                   "additional": {
                        "owner": {
                             "gid": 100,
                             "group": "users",
                             "uid": 1024,
                             "user": "admin"
                        },
                        "real_path": "/volume1/photo",
                        "time": {
                             "atime": 1371630215,
                             "crtime" :1352168821,
                             "ctime": 1368769689,
                             "mtime": 1368769689
                        }
                   },
                   "isdir": true,
                   "name": "photo",
                   "path": "/photo"
               }
           ]
      },
      "success": true
  }




Step 4: Logout
When finished with the procedure, you should log out of the current session. The session will be ended by calling
the logout method in SYNO.API.Auth. If you want to log out a specific session, you can pass the _sid
parameter.

Example:

  http://myds.com:5000/webapi/auth.cgi?api=SYNO.API.Auth&version=1&method=logout&session=FileStation




14                                                                Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API




Chpater 3: Base API
API List
The following table is the overview of two fundamental APIs defined in this chapter:

                  API Name                                                Description

     SYNO.API.Info                                Provide available API info.

     SYNO.API.Auth                                Perform login and logout.




15                                                                Copyright © Synology Inc. All Rights Reserved.
                                                                                 Synology File Station Official API




SYNO.API.Info
Overview
Availability: Since DSM 4.0

Version: 1


Method

 Query
Request:

     Parameter                                        Description                                      Availability

     query            API names, separated by a comma "," or use "all" to get all supported
                                                                                                       1 and later
                      APIs.


Example:

  GET /webapi/query.cgi?api=SYNO.API.Info&version=1&method=query&query=all



Response:

Contains API description objects.

            Parameter                                  Description                                Availability

     key                             API name.                                                1 and later

     path                            API path.                                                1 and later

     minVersion                      Minimum supported API version.                           1 and later

     maxVersion                      Maximum supported API version.                           1 and later


Example:

  {
       "data": {
             "SYNO.API.Auth": {
                  "path": "auth.cgi",
                  "minVersion": 1,
                  "maxVersion": 3
             },
             "SYNO.FileStation.List": {
                  "path": "FileStation/file_share.cgi",
                  "minVersion": 1,
                  "maxVersion": 1
             }
       },
       "success":true
  }




16                                                                    Copyright © Synology Inc. All Rights Reserved.
                                          Synology File Station Official API


API Error Code
No specific API error codes.




17                             Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API




SYNO.API.Auth
Overview
Availability: Since DSM 4.0

Version: 3 (Since DSM 4.2), 2 (Since DSM 4.1)


Method

 Login
Request:

     Parameter                                      Description                                   Availability

     account       Login account name.                                                            1 and later

     passwd        Login account password.                                                        1 and later

     session       Login session name.                                                            1 and later

                   Returned format of session ID. The following are the two possible options
                   and the default value is cookie .
                    cookie : The login session ID will be set to "id" key in cookie of
     format                                                                                       2 and later
                   HTTP/HTTPS header of response.
                    sid : The login sid will only be returned as response JSON data and "id"
                   key will not be set in cookie.

                   Reserved key. DSM 4.2 and later support a 2-step verification option with
     otp_code      an OTP code. If it's enabled, the user is required to enter a verification     3 and later
                   code to log in to DSM sessions. However, WebAPI doesn't support it yet.

Note: The applied sid will expire after 7 days by default.

Example:

  GET /webapi/auth.cgi?api=SYNO.API.Auth&version=3&method=login&account=admin&passwd=12345&
  session=FileStation&format=cookie



Response:

     Parameter                                      Description                                   Availability

                   Authorized session ID. When the user log in with format=sid , cookie will
     sid           not be set and each API request should provide a request parameter             2 and later
                    _sid=<sid> along with other parameters.



Example:

  {
       "sid":"xJoGn-S-K_Cx0zF_MA1xDhrQBVlAYTMBK6hxNHHsD6Y3CB8epaMRJ5JiHF7VHON5JV30lFwNPBU_tmQ_Ub1Q6M"
  }




18                                                                Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API


 Logout
Request:

           Parameter                               Description                                Availability

     session                 Session name to be logged out.                              1 and later


Example:

  GET /webapi/auth.cgi?api=SYNO.API.Auth&version=1&method=logout&session=FileStation



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code

           Code                                               Description

     400               No such account or incorrect password

     401               Account disabled

     402               Permission denied

     403               2-step verification code required

     404               Failed to authenticate 2-step verification code




19                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API




Chpater 4: File Station API

API List
The following table is the overview of all File Station APIs defined in this chapter. All File Station APIs are
required to login with SYNO.API.Auth and session=FileStation.

                    API Name                                                    Description

     SYNO.FileStation.Info                            Provide File Station info.

     SYNO.FileStation.List                            List all shared folders, enumerate files in a shared folder,
                                                      and get detailed file information.

     SYNO.FileStation.Search                          Search files on given criteria.

                                                      List all mount point folders of virtual file system, e.g., CIFS
     SYNO.FileStation.VirtualFolder
                                                      or ISO.

     SYNO.FileStation.Favorite                        Add a folder to user's favorites or perform operations on
                                                      user's favorites.

     SYNO.FileStation.Thumb                           Get a thumbnail of a file.

     SYNO.FileStation.DirSize                         Get the total size of files/folders within folder(s).

     SYNO.FileStation.MD5                             Get MD5 of a file.

     SYNO.FileStation.CheckPermission                 Check if the file/folder has permission of a file/folder or not.

     SYNO.FileStation.Upload                          Upload a file.

     SYNO.FileStation.Download                        Download files/folders.

                                                      Generate a sharing link to share files/folders with other
     SYNO.FileStation.Sharing
                                                      people and perform operations on sharing links.

     SYNO.FileStation.CreateFolder                    Create folder(s).

     SYNO.FileStation.Rename                          Rename a file/folder.

     SYNO.FileStation.CopyMove                        Copy/Move files/folders.

     SYNO.FileStation.Delete                          Delete files/folders.

     SYNO.FileStation.Extract                         Extract an archive and perform operations on an archive.

     SYNO.FileStation.Compress                        Compress files/folders.

                                                      Get information regarding tasks of file operations which are
     SYNO.FileStation.BackgroundTask                  run as the background process including copy, move,
                                                      delete, compress and extract tasks or perform operations
                                                      on these background tasks.




20                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API




SYNO.FileStation.Info
Description
Provide File Station information.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 get
Description:

Provide File Station information.

Request:

No parameters are required.

Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Info&version=2&method=get



Response:

<data>   object definitions:

               Parameter                 Type                     Description                     Availability

     is_manager                        Boolean      If the logged-in user is an administrator.    2 and later

                                                    Types of virtual file system which the
                                                    logged user is able to mount on. DSM
     support_virtual_protocol                       6.0 supports CIFS, NFS and ISO of
                                       String                                                     2 and later
                                                    virtual file system. Different types are
                                                    separated with a comma, for example:
                                                    cifs,nfs,iso.

     support_sharing                                If the logged-in user can sharing file(s) /
                                       Boolean                                                    2 and later
                                                    folder(s) or not.

     hostname                          String       DSM host name.                                2 and later


Example:




21                                                               Copyright © Synology Inc. All Rights Reserved.
                                                          Synology File Station Official API


  {
      "hostname": "test",
      "is_manager": true,
      "support_sharing": true,
      "support_virtual_protocol": "cifs,iso"
  }




API Error Code
No specific API error codes.




22                                             Copyright © Synology Inc. All Rights Reserved.
                                                                                  Synology File Station Official API




SYNO.FileStation.List
Description
List all shared folders, enumerate files in a shared folder, and get detailed file information.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 list_share
Description:

List all shared folders.

Availability:

Since version 2.

Request:




23                                                                    Copyright © Synology Inc. All Rights Reserved.
                                                                         Synology File Station Official API


                                                                                Default
       Parameter               Description                   Value                           Availability
                                                                                 Value

                      Optional. Specify how many
     offset           shared folders are skipped
                                                       Integer                  0            2 and later
                      before beginning to return
                      listed shared folders.

                      Optional. Number of shared
     limit            folders requested. 0 lists all   Integer                  0            2 and later
                      shared folders.

                      Optional. Specify which file
                      information to sort on.
                      Options include:
                      name: file name.
                                                       name, user,
                      user: file owner.
     sort_by                                           group, mtime,
                      group: file group.                                        name         2 and later
                                                       atime, ctime,
                      mtime: last modified time.
                                                       crtime or posix
                      atime: last access time.
                      ctime: last change time.
                      crtime: create time.
                      posix: POSIX permission.

                      Optional. Specify to sort
                      ascending or to sort
     sort_direction   descending.
                                                       asc or desc              asc          2 and later
                      Options include:
                      asc: sort ascending.
                      desc: sort descending.

                      Optional.
                       true : List writable shared
     onlywritable     folders.                         true or false            false        2 and later
                       false : List writable and
                      read-only shared folders.




24                                                         Copyright © Synology Inc. All Rights Reserved.
                                                                                     Synology File Station Official API


                                                                                             Default
       Parameter                         Description                         Value                       Availability
                                                                                              Value

                               Optional. Additional requested
                               file information separated by a
                               comma "," and around the
                               brackets. When an additional
                               option is requested,
                               responded objects will be
                               provided in the specified
                               additional option.
                               Options include:
                                     real_path: return a real
                                     path in volume.
                                     size: return file byte size.
                                     owner: return information
                                     about file owner including
                                     user name, group name,         real_path, owner,
                                     UID and GID.                   time, perm,
     additional                      time: return information       mount_point_type,        (None)      2 and later
                                     about time including last      sync_share, or
                                     access time, last              volume_status
                                     modified time, last
                                     change time and create
                                     time.
                                     perm: return information
                                     about file permission.
                                     mount_point_type:
                                     return a type of a virtual
                                     file system of a mount
                                     point.
                                     volume_status: return
                                     volume statuses
                                     including free space, total
                                     space and read-only
                                     status.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=list_share&
 additional=%5B%22real_path%22%2C%22owner%2Ctime%22%5D



Response:

<data>   object definitions:

     Parameter                     Type                               Description                       Availability

     total            Integer                            Total number of shared folders.               2 and later

     offset           Integer                            Requested offset.                             2 and later

     shares            <JSON-Style Array>                Array of <shared folder> objects.             2 and later

<shared folder>   object definition:




25                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                                          Synology File Station Official API


      Parameter                               Type                                  Description                  Availability

     path                 String                                         Path of a shared folder.                2 and later

     name                 String                                         Name of a shared folder.                2 and later

     additional            <shared-folder additional>        object      Shared-folder additional object.        2 and later

<shared-folder additional>          object definition:

           Parameter                          Type                            Description                        Availability

                                                               Real path of a shared folder in a volume
     real_path                       String                                                                      2 and later
                                                               space.

     owner                                                     File owner information including user
                                     <owner>    object                                                           2 and later
                                                               name, group name, UID and GID.

                                                               Time information of file including last
     time                            <time>    object          access time, last modified time, last             2 and later
                                                               change time, and creation time.
                                     <shared-folder
     perm                            perm>    object           File permission information.                      2 and later


     mount_point_type                                          Type of a virtual file system of a mount
                                     String                                                                      2 and later
                                                               point.

     volume_status
                                     <volume_status>           Volume status including free space, total
                                     object                                                                      2 and later
                                                               space and read-only status.

<owner>      object definition:

        Parameter                     Type                            Description                            Availability

     user                         String                User name of file owner.                         2 and later

     group                        String                Group name of file group.                        2 and later

     uid                          Integer               File UID.                                        2 and later

     gid                          Integer               File GID.                                        2 and later

<time>      object definition:

     Parameter                      Type                                     Description                         Availability

                       Linux timestamp in
     atime                                                  Linux timestamp of last access in second.            2 and later
                       second

                       Linux timestamp in                   Linux timestamp of last modification in
     mtime                                                                                                       2 and later
                       second                               second.

                       Linux timestamp in
     ctime                                                  Linux timestamp of last change in second.            2 and later
                       second

     crtime            Linux timestamp in
                                                            Linux timestamp of create time in second.            2 and later
                       second

Note: Linux timestamp in second, defined as the number of seconds that have elapsed since 00:00:00
Coordinated Universal Time (UTC), Thursday, 1 January 1970.

<shared-folder perm>       object definition:




26                                                                           Copyright © Synology Inc. All Rights Reserved.
                                                                                        Synology File Station Official API


      Parameter                 Type                                  Description                           Availability

                                                "RW": The shared folder is writable; "RO": the
     share_right           String                                                                           2 and later
                                                shared folder is read-only.

                                                POSIX file permission, For example, 777 means
                                                owner, group or other has all permission; 764
     posix                 Integer                                                                          2 and later
                                                means owner has all permission, group has
                                                read/write permission, other has read permission.
                            <adv_right>
     adv_right             object               Special privilege of the shared folder.                     2 and later


     acl_enable                                 If Windows ACL privilege of the shared folder is
                           Boolean                                                                          2 and later
                                                enabled or not.

                                                 true : The privilege of the shared folder is set to be
     is_acl_mode           Boolean              ACL-mode. false : The privilege of the shared               2 and later
                                                folder is set to be POSIX-mode.

                            <acl>
                                                Windows ACL privilege. If a shared folder is set to
     acl                   object               be POSIX-mode, these values of Windows ACL                  2 and later
                                                privileges are derived from the POSIX privilege.

<adv_right>      object definition:

           Parameter                  Type                             Description                          Availability

                                                  If a non-administrator user can download files in
     disable_download               Boolean       this shared folder through                                2 and later
                                                  SYNO.FileStation.Download API or not.

                                                  If a non-administrator user can enumerate files in
     disable_list                   Boolean       this shared folder though SYNO.FileStation.List           2 and later
                                                  API with list method or not.

                                                  If a non-administrator user can modify or overwrite
     disable_modify                 Boolean                                                                 2 and later
                                                  files in this shared folder or not.

<acl>      object definition:

     Parameter           Type                                    Description                                Availability

     append                            If a logged-in user has a privilege to append data or create
                       Boolean                                                                              2 and later
                                       folders within this folder or not.

                                       If a logged-in user has a privilege to delete a file/a folder
     del               Boolean                                                                              2 and later
                                       within this folder or not.

                                       If a logged-in user has a privilege to execute files/traverse
     exec              Boolean                                                                              2 and later
                                       folders within this folder or not.

     read                              If a logged-in user has a privilege to read data or list folder
                       Boolean                                                                              2 and later
                                       within this folder or not.

     write                             If a logged-in user has a privilege to write data or create files
                       Boolean                                                                              2 and later
                                       within this folder or not.

<volume_status>       object definition:




27                                                                         Copyright © Synology Inc. All Rights Reserved.
                                                                                       Synology File Station Official API


     Parameter               Type                                  Description                             Availability

                                            Byte size of free space of a volume where a shared folder
     freespace              Integer                                                                        2 and later
                                            is located.

     totalspace                             Byte size of total space of a volume where a shared folder
                            Integer                                                                        2 and later
                                            is located.

                                             true : A volume where a shared folder is located is read-
     readonly               Boolean                                                                        2 and later
                                            only; false : It's writable.


Example:

 {
        "shares": [
             {
                  "isdir": true,
                  "name": "video",
                  "path": "/video",
                  "additional": {
                       "owner": {
                             "gid": 100,
                             "group": "users",
                             "uid": 1024,
                             "user": "admin"
                       },
                       "real_path": "/volume1/video",
                       "time": {
                             "atime": 1374918626,
                             "crtime": 1363259974,
                             "ctime": 1371713685,
                             "mtime": 1371713685
                       }
                  }
             },
             {
                  "isdir": true,
                  "name": "photo",
                  "path": "/photo",
                  "additional": {
                       "owner": {
                             "gid": 100,
                             "group": "users",
                             "uid": 1024,
                             "user": "admin"
                       },
                       "real_path": "/volume1/photo",
                       "time": {
                             "atime": 1371630215,
                             "crtime": 1352168821,
                             "ctime": 1368769689,
                             "mtime": 1368769689
                       }
                  }
             }
        ],
        "offset": 0,
        "total": 2
 }




 list




28                                                                         Copyright © Synology Inc. All Rights Reserved.
                                                Synology File Station Official API


Description:

Enumerate files in a given folder.

Availability:

Since version 2.

Request:




29                                   Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API


                                                                                    Default
       Parameter                Description                        Value                         Availability
                                                                                     Value

     folder_path      A listed folder path starting
                                                          String                    (None)       2 and later
                      with a shared folder.

                      Optional. Specify how many
     offset           files are skipped before            Integer                   0            2 and later
                      beginning to return listed files.

                      Optional. Number of files
     limit            requested. 0 indicates to list      Integer                   0            2 and later
                      all files with a given folder.

                      Optional. Specify which file
                      information to sort on.
                      Options include:
                      name: file name.
                      size: file size.                    name, size, user,
                      user: file owner.                   group, mtime,
     sort_by          group: file group.                  atime, ctime,             name         2 and later
                      mtime: last modified time.          crtime, posix or
                      atime: last access time.            type
                      ctime: last change time.
                      crtime: create time.
                      posix: POSIX permission.
                      type: file extension.

                      Optional. Specify to sort
                      ascending or to sort
                      descending.
     sort_direction                                       asc or desc               asc          2 and later
                      Options include:
                      asc: sort ascending.
                      desc: sort descending.

                      Optional. Given glob pattern(s)
                      to find files whose names and
                      extensions match a case-
                      insensitive glob pattern.
                      Note:
                      1. If the pattern doesn't
     pattern          contain any glob syntax (? and      Glob patterns             (None)       2 and later
                      *), * of glob syntax will be
                      added at begin and end of the
                      string automatically for
                      partially matching the pattern.
                      2. You can use "," to separate
                      multiple glob patterns.**

                      Optional. "file": only
                      enumerate regular files; "dir":
     filetype         only enumerate folders; "all"       file, dir or all          all          2 and later
                      enumerate regular files and
                      folders.

                      Optional. Folder path starting
                      with a shared folder. Return all
                      files and sub-folders within
                       folder_path path until
     goto_path         goto_path path recursively.        String                    (None)       2 and later

                      Note: goto_path is only valid
                      with parameter "additional"
                      contains real_path.




30                                                            Copyright © Synology Inc. All Rights Reserved.
                                                                                        Synology File Station Official API


                                                                                               Default
       Parameter                         Description                        Value                            Availability
                                                                                                Value

                               Optional. Additional requested
                               file information separated by a
                               comma "," and around the
                               brackets. When an additional
                               option is requested,
                               responded objects will be
                               provided in the specified
                               additional option.
                               Options include:
                                     real_path: return a real
                                     path in volume.
                                     size: return file byte size.
                                     owner: return information
                                     about file owner including       real_path, size,
     additional                      user name, group name,           owner, time,
                                                                                               (None)        2 and later
                                     UID and GID.                     perm, type or
                                     time: return information         mount_point_type
                                     about time including last
                                     access time, last modified
                                     time, last change time
                                     and create time.
                                     perm: return information
                                     about file permission.
                                     mount_point_type:
                                     return a type of a virtual
                                     file system of a mount
                                     point.
                                     type: return a file
                                     extension.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=list&
 additional=%5B%22real_path%22%2C%22size%22%2C%22owner%22%2C%22time%2Cperm%22%2C%22type%22%5D&
 folder_path=%22%2Fvideo%22



Response:

<data>   object definitions:

      Parameter                        Type                               Description                      Availability

     total               Integer                               Total number of files.                    2 and later

     offset              Integer                               Requested offset.                         2 and later

     files                <JSON-Style Array>                   Array of <file> objects.                  2 and later

<file>   object definition:




31                                                                       Copyright © Synology Inc. All Rights Reserved.
                                                                                                Synology File Station Official API


     Parameter                   Type                                      Description                              Availability

     path                 String                  Folder/file path starting with a shared folder.                   2 and later

     name                 String                  File name.                                                        2 and later

     isdir                Boolean                 If this file is a folder or not.                                  2 and later

                           <children>
                                                  File list within a folder which is described by a <file>
     children             object                  object. The value is returned, only if goto_path                  2 and later
                                                  parameter is given.
                           <file
     additional           additional>             File additional object.                                           2 and later
                          object

<children>      object definition:

      Parameter                             Type                                     Description                  Availability

     total                  Integer                                   Total number of files.                    2 and later

     offset                 Integer                                   Requested offset.                         2 and later

     files                   <JSON-Style Array>                       Array of <file> objects.                  2 and later

<file additional>       object definition:

           Parameter                     Type                                 Description                           Availability

     real_path                       String             Real path starting with a volume path.                      2 and later

     size                            Integer            File size.                                                  2 and later

     owner
                                        <owner>         File owner information including user name,
                                     object                                                                         2 and later
                                                        group name, UID and GID.

                                        <time>
                                                        Time information of file including last access time,
     time                            object             last modified time, last change time and create             2 and later
                                                        time.
                                        <perm>
     perm                            object             File permission information.                                2 and later

     mount_point_type                String             A type of a virtual file system of a mount point.           2 and later

     type                            String             File extension.                                             2 and later

<owner>      object definition:

       Parameter                        Type                              Description                           Availability

     user                         String                 User name of file owner.                           2 and later

     group                        String                 Group name of file group.                          2 and later

     uid                          Integer                File UID.                                          2 and later

     gid                          Integer                File GID.                                          2 and later

<time>      object definition:




32                                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                        Synology File Station Official API


     Parameter                     Type                                   Description                       Availability

                       Linux timestamp in
     atime                                               Linux timestamp of last access in second.          2 and later
                       second

     mtime             Linux timestamp in                Linux timestamp of last modification in
                                                                                                            2 and later
                       second                            second.

     ctime             Linux timestamp in
                                                         Linux timestamp of last change in second.          2 and later
                       second

     crtime            Linux timestamp in
                                                         Linux timestamp of create time in second.          2 and later
                       second

Note: Linux timestamp, defined as the number of seconds that have elapsed since 00:00:00 Coordinated
Universal Time (UTC), Thursday, 1 January 1970.

<perm>      object definition:

      Parameter                 Type                               Description                              Availability

                                           POSIX file permission. For example, 777 means owner,
     posix                                 group or other has all permission; 764 means owner has
                           Integer                                                                          2 and later
                                           all permission, group has read/write permission, other
                                           has read permission.

                                            true : the privilege of the shared folder is set to be ACL-
     is_acl_mode           Boolean         mode; false : the privilege of the shared folder is set to       2 and later
                                           be POSIX-mode.

                                           Windows ACL privilege. If a file is set to be POSIX-
     acl                   Object          mode, these values of Windows ACL privilege are                  2 and later
                                           derived from the POSIX privilege.

<acl>      object definition:

     Parameter           Type                                    Description                                Availability

     append                            If a logged-in user has a privilege to append data or create
                       Boolean                                                                              2 and later
                                       folders within this folder or not.

     del                               If a logged-in user has a privilege to delete a file/a folder
                       Boolean                                                                              2 and later
                                       within this folder or not.

     exec                              If a logged-in user has a privilege to execute files or traverse
                       Boolean                                                                              2 and later
                                       folders within this folder or not.

     read                              If a logged-in user has a privilege to read data or list folder
                       Boolean                                                                              2 and later
                                       within this folder or not.

     write                             If a logged-in user has a privilege to write data or create files
                       Boolean                                                                              2 and later
                                       within this folder or not.


Example:




33                                                                         Copyright © Synology Inc. All Rights Reserved.
                                                                     Synology File Station Official API


 {
     "files": [
         {
              "additional": {
                   "owner": {
                        "gid": 100,
                        "group": "users",
                        "uid": 1024,
                        "user": "admin"
                   },
                   "perm": {
                        "acl": {
                              "append": true,
                              "del": true,
                              "exec": true,
                              "read": true,
                              "write": true
                        },
                        "is_acl_mode": false,
                        "posix": 777
                   },
                   "real_path": "/volume1/video/1",
                   "size": 4096,
                   "time":{
                        "atime": 1370104559,
                        "crtime": 1370104559,
                        "ctime": 1370104559,
                        "mtime": 1369728913
                   },
                   "type": ""
              },
              "isdir": true,
              "name": "1",
              "path": "/video/1"
         },
         {
              "additional": {
                   "owner": {
                        "gid": 100,
                        "group": "users",
                        "uid": 1024,
                        "user": "admin"
                   },
                   "perm": {
                        "acl": {
                              "append": true,
                              "del": true,
                              "exec": true,
                              "read": true,
                              "write": true
                        },
                        "is_acl_mode": false,
                        "posix": 777
                   },
                   "real_path": "/volume1/video/2.txt",
                   "size": 12800,
                   "time":{
                        "atime": 1369964337,
                        "crtime": 1369964337,
                        "ctime": 1372410504,
                        "mtime": 1369964408
                   },
                   "type": "TXT"
              },
              "isdir": false,




34                                                        Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API

                "name": "2.txt",
                "path": "/video/2.txt"
            }
       ],
       "offset": 0,
       "total": 2
  }




 getinfo
Description:

Get information of file(s).

Availability:

Since version 2.

Request:

                                                                                        Default
      Parameter                    Description                       Value                          Availability
                                                                                         Value

                       One or more folder/file path(s)
                       starting with a shared folder,
     path                                                   String                      (None)      2 and later
                       separated by a comma "," and
                       around backets.

                       Optional. Additional requested
                       file information, separated by a
                       comma "," and around the
                       brackets. When an additional
                       option is requested, responded
                       objects will be provided in the
                       specified additional option.
                       Options include:
                             real_path: return a real
                             path in volume.
                             size: return file byte size.
                             owner: return information
                                                            real_path, size,
                             about file owner including
                                                            owner, time, perm,
     additional              user name, group name,                                     (None)      2 and later
                                                            type or
                             UID and GID.
                                                            mount_point_type</li>
                             time: return information
                             about time including last
                             access time, last modified
                             time, last change time and
                             create time.
                             perm: return information
                             about file permission.
                             mount_point_type: return
                             a type of a virtual file
                             system of a mount point.
                             type: return a file
                             extension


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.List&version=2&method=getinfo&additional=%5B%22real_path%22%2C
  %22size%2Cowner%22%2C%22time%2Cperm%2C%22type%22%5D&path=%5B%22%2Fvideo%2F1%22%2C%22%2Fvideo%2F2.txt%22%5D




35                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                        Synology File Station Official API


Response:

<data>      object definitions:

      Parameter                        Type                               Description                    Availability

     files                   <JSON-Style Array>               Array of <file> objects.                 2 and later

<file>      object definition:

     Parameter                      Type                                   Description                      Availability

     path                                                Folder/file path starting with a shared
                          String                                                                            2 and later
                                                         folder.

     name                 String                         File name.                                         2 and later

     isdir                Boolean                        If this file is a folder or not.                   2 and later
                           <file additional>
     additional           object                         File additional object.                            2 and later


<file additional>       object definition: Same as definition in the list method.

Example:




36                                                                        Copyright © Synology Inc. All Rights Reserved.
                                                                     Synology File Station Official API


 {
     "files": [
         {
              "additional": {
                   "owner": {
                        "gid": 100,
                        "group": "users",
                        "uid": 1024,
                        "user": "admin"
                   },
                   "perm": {
                        "acl": {
                             "append": true,
                             "del": true,
                             "exec": true,
                             "read": true,
                             "write": true
                        },
                        "is_acl_mode": false,
                        "posix": 777
                   },
                   "real_path": "/volume1/video/1",
                   "size": 4096,
                   "time": {
                        "atime": 1370104559,
                        "crtime": 1370104559,
                        "ctime": 1370104559,
                        "mtime": 1369728913
                   },
                   "type": ""
              },
              "isdir": true,
              "name": "1",
              "path": "/video/1"
         },
         {
              "additional": {
                   "owner": {
                        "gid": 100,
                        "group": "users",
                        "uid": 1024,
                        "user": "admin"
                   },
                   "perm": {
                        "acl": {
                             "append": true,
                             "del": true,
                             "exec": true,
                             "read": true,
                             "write": true
                        },
                        "is_acl_mode": false,
                        "posix": 777
                   },
                   "real_path": "/volume1/video/2.txt",
                   "size": 12800,
                   "time": {
                        "atime": 1369964337,
                        "crtime": 1369964337,
                        "ctime": 1372410504,
                        "mtime": 1369964408
                   },
                   "type": "TXT"
              },
              "isdir": false,




37                                                        Copyright © Synology Inc. All Rights Reserved.
                                                  Synology File Station Official API

              "name": "2.txt",
              "path": "/video/2.txt"
          }
      ]
  }




API Error Code
No specific API error codes.




38                                     Copyright © Synology Inc. All Rights Reserved.
                                                                                  Synology File Station Official API




SYNO.FileStation.Search
Description
Search files according to given criteria.

This is a non-blocking API. You need to start to search files with the start method. Then, you should poll
requests with list method to get more information, or make a request with the stop method to cancel the
operation. Otherwise, search results are stored in a search temporary database so you need to call clean
method to delete it at the end of operation.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 start
Description:

Start to search files according to given criteria. If more than one criterion is given in different parameters,
searched files match all these criteria.

Availability:

Since version 2.

Request:




39                                                                    Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API


                                                                                      Default
      Parameter                    Description                          Value                      Availability
                                                                                       Value

                   A searched folder path starting with a
     folder_path   shared folder. One or more folder paths to
                                                                      String          (None)       2 and later
                   be searched, separated by commas ","
                   and around brackets.

     recursive     Optional. If searching files within a folder
                                                                      Boolean         true         2 and later
                   and subfolders recursively or not.

                   Optional. Search for files whose names
                   and extensions match a case-insensitive
                   glob pattern.
                   Note:
                   1. If the pattern doesn't contain any glob
     pattern                                                          Glob
                   syntax (? and *), * of glob syntax will be                         (None)       2 and later
                                                                      patterns
                   added at begin and end of the string
                   automatically for partially matching the
                   pattern.
                   2. You can use " " to separate multiple
                   glob patterns.

                   Optional. Search for files whose
                   extensions match a file type pattern in a
     extension     case-insensitive glob pattern. If you give         Glob
                                                                                      (None)       2 and later
                   this criterion, folders aren't matched.            patterns
                   Note: You can use commas "," to separate
                   multiple glob patterns.

                   Optional. "file": enumerate regular files;
     filetype                                                         file, dir or
                   "dir": enumerate folders; "all" enumerate                          all          2 and later
                                                                      all
                   regular files and folders.

     size_from     Optional. Search for files whose sizes are
                                                                      Byte size       (None)       2 and later
                   greater than the given byte size.

     size_to       Optional. Search for files whose sizes are
                                                                      Byte size       (None)       2 and later
                   less than the given byte size.

                   Optional. Search for files whose last              Linux
     mtime_from    modified time after the given Linux                timestamp       (None)       2 and later
                   timestamp in second.                               in second

                   Optional. Search for files whose last              Linux
     mtime_to      modified time before the given Linux               timestamp       (None)       2 and later
                   timestamp in second.                               in second

                   Optional. Search for files whose create            Linux
     crtime_from   time after the given Linux timestamp in            timestamp       (None)       2 and later
                   second.                                            in second

                   Optional. Search for files whose create            Linux
     crtime_to     time before the given Linux timestamp in           timestamp       (None)       2 and later
                   second.                                            in second

                   Optional. Search for files whose last              Linux
     atime_from    access time after the given Linux                  timestamp       (None)       2 and later
                   timestamp in second.                               in second

                   Optional. Search for files whose last              Linux
     atime_to      access time before the given Linux                 timestamp       (None)       2 and later
                   timestamp in second.                               in second




40                                                                Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API


                                                                                           Default
      Parameter                         Description                          Value                      Availability
                                                                                            Value

                         Optional. Search for files whose user
     owner               name matches this criterion. This criterion       String          (None)       2 and later
                         is case-insensitive.

                         Optional. Search for files whose group
     group               name matches this criterion. This criterion       String          (None)       2 and later
                         is case-insensitive.

Note: Linux timestamp in second, defined as the number of seconds that have elapsed since 00:00:00
Coordinated Universal Time (UTC), Thursday, 1 January 1970.

Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Search&version=2&method=start&
  folder_path=%5B%22%2Fvideo%22%5D&pattern="1"



Response:

<data>    object definitions:

        Parameter               Type                        Description                              Availability

     taskid                 String         A unique ID for the search task                       2 and later


Example:

  {
      "taskid": "51CE617CF57B24E5"
  }




 list
Description:

List matched files in a search temporary database. You can check the finished value in response to know if the
search operation is processing or has been finished.

Availability:

Since version 2.

Request:




41                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API


                                                                                    Default
       Parameter                  Description                        Value                       Availability
                                                                                     Value

                      A unique ID for the search task
     taskid           which is obtained from start               String             (None)       2 and later
                      method.

                      Optional. Specify how many
     offset           matched files are skipped before
                                                                 Integer            0            2 and later
                      beginning to return listed matched
                      files.

                      Optional. Number of matched files
     limit            requested. -1 indicates to list all
                                                                 Integer            0            2 and later
                      matched files. 0 indicates to list
                      nothing.

                      Optional. Specify which file
                      information to sort on.
                      Options include:
                      name: file name.
                                                                 name, size,
                      size: file size.
                                                                 user, group,
                      user: file owner.
     sort_by                                                     mtime,
                      group: file group.                                            name         2 and later
                                                                 atime, ctime,
                      mtime: last modified time.
                                                                 crtime, posix
                      atime: last access time.
                                                                 or type
                      ctime: last change time.
                      crtime: create time.
                      posix: POSIX permission.
                      type: file extension.

                      Optional. Specify to sort ascending
                      or to sort descending.
     sort_direction   Options include:                           asc or desc        asc          2 and later
                      asc: sort ascending.
                      desc: sort descending.

                      Optional. Given glob pattern(s) to
                      find files whose names and
                      extensions match a case-
                      insensitive glob pattern.
                      Note:
     pattern          1. If the pattern doesn't contain any      Glob
                                                                                    String       2 and later
                      glob syntax (? and *), * of glob           patterns
                      syntax will be added at begin and
                      end of the string automatically for
                      partially matching the pattern.
                      2. You can use " " to separate
                      multiple glob patterns.

                      Optional. "file": enumerate regular
     filetype         files; "dir": enumerate folders; "all"     file, dir or all   all          2 and later
                      enumerate regular files and folders.




42                                                             Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API


                                                                                            Default
       Parameter                          Description                       Value                       Availability
                                                                                             Value

                               Optional. Additional requested file
                               information separated by a comma
                               "," and around the brackets. When
                               an additional option is requested,
                               responded objects will be provided
                               in the specified additional option.
                               Options include:
                               real_path: return a real path in
                               volume.                                  real_path,
     additional                size: return file byte size.             size, owner,
                                                                                            (None)      2 and later
                               owner: returns information about         time, perm
                               file owner including user name,          or type
                               group name, UID and GID.
                               time: return information about time
                               including last access time, last
                               modified time, last change time and
                               create time.
                               perm: return information about file
                               permission.
                               type: return a file extension.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Search&version=2&method=list&
  additional=%5B%22real_path%22%2C%22size%22%2C%22owner%22%2C%22time%22%2C%22perm%22%2C%22type%22%5D&
  taskid=%2251CE617CF57B24E5%22&limit=-1



Response:

<data>   object definitions:

     Parameter                   Type                                Description                       Availability

     total            Integer                       Total number of matched files.                    2 and later

     offset           Integer                       Requested offset.                                 2 and later

     finished         Boolean                       If the searching task is finished or not.         2 and later

     files             <JSON-Style Array>           Array of <file> objects.                          2 and later

<file>   object definitions:

Same as definition in the list method of SYNO.FileStation.List API

Example:




43                                                                    Copyright © Synology Inc. All Rights Reserved.
                                                                          Synology File Station Official API


 {
     "files": [
         {
              "additional": {
                   "owner": {
                        "gid": 100,
                        "group": "users",
                        "uid": 1024,
                        "user": "admin"
                   },
                   "perm":     {
                        "acl": {
                             "append": true,
                             "del": true,
                             "exec": true,
                             "read": true,
                             "write": true
                        },
                        "is_acl_mode": false,
                        "posix": 644
                   },
                   "real_path": "/volume1/video/12",
                   "size": 0,
                   "time": {
                        "atime": 1370002059,
                        "crtime": 1370002059,
                        "ctime": 1370002099,
                        "mtime": 1370002059
                   },
                   "type": ""
              },
              "isdir": false,
              "name": "12",
              "path": "/video/12"
         },
         {
              "additional": {
                   "owner": {
                        "gid": 100,
                        "group": "users",
                        "uid": 1024,
                        "user": "admin"
                   },
                   "perm": {
                        "acl": {
                             "append": true,
                             "del": true,
                             "exec": true,
                             "read": true,
                             "write": true
                        },
                        "is_acl_mode": true,
                        "posix": 70
                   },
                   "real_path": "/volume1/video/1GFILE.txt",
                   "size": 1073741825,
                   "time": {
                        "atime": 1370522981,
                        "crtime": 1370522690,
                        "ctime": 1370522815,
                        "mtime": 1370522814
                   },
                   "type": "TXT"
              },
              "isdir": false,




44                                                             Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API

                 "name": "1GFILE.txt",
                 "path": "/video/1GFILE.txt"
            }
       ],
       "finished": true,
       "offset": 0,
       "total": 2
  }




 stop
Description:

Stop the searching task(s). The search temporary database won't be deleted, so it's possible to list the search
result using list method after stopping it.

Availability:

Since version 2.

Request:

                                                                                        Default
     Parameter                           Description                         Value                  Availability
                                                                                         Value

                      Unique ID(s) for the search task which are
                      obtained from start method. Specify multiple
     taskid                                                                  String     (None)      2 and later
                      search task IDs separated by a comma "," and
                      around the brackets.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Search&version=1&method=stop&taskid=%2251CE617CF57B24E5%22



Response:

No specific response. It returns an empty success response if completed without error.


 clean
Description:

Delete search temporary database(s).

Availability:

Since version 1.

Request:

                                                                                        Default
     Parameter                           Description                         Value                  Availability
                                                                                         Value

                      Unique ID(s) for the search task which are
     taskid           obtained from start method. Specify multiple
                                                                             String     (None)      2 and later
                      search task IDs separated by a comma "," and
                      around the brackets.




45                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Search&version=1&method=clean&taskid=%2251CE617CF57B24E5%22



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code
No specific API error codes.




46                                                               Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API




SYNO.FileStation.VirtualFolder
Description
List all mount point folders of virtual file system, e.g., CIFS or ISO.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 list
Description:

List all mount point folders on one given type of virtual file system.

Availability:

Since version 2.

Request:




47                                                                       Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API


                                                                                    Default
       Parameter                Description                     Value                            Availability
                                                                                     Value

     type             A type of virtual file systems,
                                                          Nfs, cifs or iso          (None)       2 and later
                      e.g., NFS, CIFS or ISO.

                      Optional. Specify how many
                      mount point folders are
     offset           skipped before beginning to         Integer                   0            2 and later
                      return listed mount point
                      folders in virtual file system.

                      Optional. Number of mount
     limit            point folders requested. 0
                                                          Integer                   0            2 and later
                      indicates to list all mount point
                      folders in virtual file system.

                      Optional. Specify which file
                      information to sort on.
                      Options include:
                      name: file name.
                                                          name, user,
                      user: file owner.
     sort_by                                              group, mtime,
                      group: file group.                                            Name         2 and later
                                                          atime, ctime,
                      mtime: last modified time.
                                                          crtime or posix
                      atime: last access time.
                      ctime: last change time.
                      crtime: create time.
                      posix: POSIX permission.

                      Optional. Specify to sort
                      ascending or to sort
     sort_direction   descending.
                                                          asc or desc               asc          2 and later
                      Options include:
                      asc: sort ascending.
                      desc: sort descending.

                      Optional. Additional requested
                      file information separated by a
                      comma "," and around the
                      brackets. When an additional
                      option is requested,
                      responded objects will be
                      provided in the specified
                      additional option.
                      Options include:
                      real_path: return a real path
                      in volume.
                      size: return file byte size.
                                                          real_path, owner,
                      owner: return information
     additional                                           time, perm,
                      about file owner including user                               (None)       2 and later
                                                          mount_point_type
                      name, group name, UID and
                                                          or volume_status
                      GID.
                      time: return information about
                      time including last access
                      time, last modified time, last
                      change time and create time.
                      perm: return information about
                      file permission.
                      volume_status: return
                      information about volume
                      status including free space,
                      total space and read-only
                      status.


Example:




48                                                           Copyright © Synology Inc. All Rights Reserved.
                                                                                     Synology File Station Official API


  GET /webapi/entry.cgi?api=SYNO.FileStation.VirtualFolder&version=2&method=list&type=%22cifs%22&
  additional=%5B%22real_path%22%2C%22owner%22%2C%22time%22%2C%22perm%22%2C%22mount_point_type
  %22%2C%22volume_status%22%5D



Response:

<data>      object definitions:

     Parameter                     Type                                Description                        Availability

     total               Integer                        Total number of mount point folders.             2 and later

     offset              Integer                        Requested offset.                                2 and later

     folders              <JSON-Style Array>            Array of <virtual folder> object.                2 and later

<virtual folder>       object definition:

     Parameter                               Type                              Description                 Availability

     path                 String                                     Path of a mount point folder.         2 and later

     name                 String                                     Name of a mount point folder.         2 and later

     additional            <virtual-folder additional>   object      Virtual folder additional object.     2 and later

<virtual-folder additional>        object definition:

         Parameter                          Type                         Description                       Availability

     real_path                     String                 Real path starting with a volume path.           2 and later

     owner                                                File owner information including user
                                    <owner>    object                                                      2 and later
                                                          name, group name, UID and GID.

                                                          Time information of file including last
     time                           <time>    object      access time, last modified time, last            2 and later
                                                          change time and create time.

     perm                           <perm>    object      File permission information.                     2 and later

     mount_point_type                                     A type of a virtual file system of a mount
                                   String                                                                  2 and later
                                                          point.

     volume_status
                                    <volume_status>       Volume status including free space, total
                                   object                                                                  2 and later
                                                          space and read-only status.

<owner> , <time>      and <perm> object definition: Same as definition in the list method of
SYNO.FileStation.List API.

<volume_status>      object definition: Same as definition in the list_share method of SYNO.FileStation.List API.

Example:




49                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                        Synology File Station Official API


  {
      "folders": [
           {
               "additional": {
                     "mount_point_type": "remote",
                     "owner": {
                          "gid": 100,
                          "group": "users",
                          "uid": 1024,
                          "user": "admin"
                     },
                     "perm": {
                          "acl": {
                               "append": true,
                               "del": true,
                               "exec": true,
                               "read": true,
                               "write": true
                          },
                          "is_acl_mode": false,
                          "posix": 777
                     },
                     "real_path": "/volume1/vidoe/remote",
                     "time": {
                          "atime": 1372313445,
                          "crtime": 1320204670,
                          "ctime": 1371206944,
                          "mtime": 1371206944
                     },
                     "volume_status": {
                          "freespace": 12282422599680,
                          "readonly": false,
                          "totalspace": 801958928384
                     }
               },
               "isdir": true,
               "name": "remote",
               "path": "/video/remote"
           }
      ],
      "offset": 0,
      "total": 1
  }




API Error Code
No specific API error codes.




50                                                           Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API




SYNO.FileStation.Favorite
Description
Add a folder to user's favorites or perform operations on user's favorites.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 list
Description:

List user's favorites.

Availability:

Since version 2.

Request:




51                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                                      Synology File Station Official API


                                                                                             Default
       Parameter                            Description                        Value                      Availability
                                                                                              Value

                            Optional. Specify how many favorites
     offset                 are skipped before beginning to return          Integer          0            2 and later
                            user's favorites.

                            Optional. Number of favorites
     limit                  requested. 0 indicates to list all              Integer          0            2 and later
                            favorites.

                            Optional. Show favorites with a given
                            favorite status. Options of favorite
                            statuses include:
                            valid: A folder which a favorite links to       valid,
     status_filter          exists.                                         broken or        all          2 and later
                            broken: A folder which a favorite links         all
                            to doesn't exist or isn't permitted to
                            access it.
                            all: Both valid and broken statuses.

                            Optional. Additional requested
                            information of a folder which a favorite
                            links to separated by a comma "," and
                            around the brackets. When an
                            additional option is requested,
                            responded objects will be provided in           name,
                            the specified additional option.                size, user,
                            Options include:                                group,
                            real_path: return a real path in volume.        mtime,
     additional             owner: return information about file            atime,           name         2 and later
                            owner including user name, group                ctime,
                            name, UID and GID.                              crtime,
                            time: return information about time             posix or
                            including last access time, last modified       type
                            time, last change time and create time.
                            perm: return information about file
                            permission.
                            mount_point_type: return a type of a
                            virtual file system of a mount point.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.Favorite&version=1&method=list



Response:

<data>   object definitions:

      Parameter                      Type                               Description                     Availability

     total               Integer                           Total number of favorites.                  2 and later

     offset              Integer                           Requested offset.                           2 and later

     favorites            <JSON-Style Array>               Array of <favorite> objects.                2 and later

<favorite>    object definition:




52                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API


      Parameter                  Type                               Description                         Availability

     path                                       Folder path of a user's favorites, starting with a
                        String                                                                          2 and later
                                                shared folder.

     name               String                  Favorite name.                                          2 and later

                                                Favorite status. Values of favorite status include:
     status                                     valid: A folder, which a favorite links to, exists.
                        String                                                                          2 and later
                                                broken: A folder, which a favorite links to, doesn't
                                                exist or is not permitted to access it.
                         <favorite
     additional         additional>             Favorite additional object.                             2 and later
                        object

<favorite additional>      object definition:

         Parameter                   Type                           Description                         Availability

     real_path                     String        Real path starting with a volume path.                 2 and later

                                    <owner>      File owner information including user name,
     owner                         object                                                               2 and later
                                                 group name, UID and GID.

                                    <time>
                                                 Time information of file including last access time,
     time                          object        last modified time, last change time and create        2 and later
                                                 time.
                                    <perm>
     perm                          object        File permission information.                           2 and later

     mount_point_type              String        A type of a virtual file system of a mount point.      2 and later

     type                          String        File extension.                                        2 and later

<owner> , <time> , <perm>        object definition: Same as definition in the list method of SYNO.FileStation.List
API.

Example:

  {
       "favorites": [
             {
                  "isdir": true,
                  "name": "My Video Shared folder",
                  "path": "/video",
                  "status": "valid"
             },
             {
                  "isdir": false,
                  "name": "deletedfolder",
                  "path": "/share/deletedfolder",
                  "status": "broken"
             }
       ],
       "offset": 0,
       "total": 2
  }




 add
Description:



53                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                                  Synology File Station Official API


Add a folder to user's favorites.

Availability:

Since version 2.

Request:

                                                                                          Default
     Parameter                           Description                           Value                  Availability
                                                                                           Value

     path           A folder path starting with a shared folder is
                                                                              String      (None)      2 and later
                    added to the user's favorites.

     name           A favorite name.                                          String      (None)      2 and later

                    Optional. Index of location of an added favorite. If
                    it's equal to -1, the favorite will be added to the
     index          last one in user's favorite. If it's between 0 ~ total    Integer     -1          2 and later
                    number of favorites-1, the favorite will be inserted
                    into user's favorites by the index.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Favorite&version=2&method=add&
  path=%22%2Fvideo%2Ffav%22&name=%22favorite_video%22



Response:

No specific response. It returns an empty success response if completed without error.


 delete
Description:

Delete a favorite in user's favorites.

Availability:

Since version 2.

Request:

                                                                                          Default
     Parameter                           Description                           Value                  Availability
                                                                                           Value

                    A folder path starting with a shared folder is
     path                                                                      String     (None)      2 and later
                    deleted from a user's favorites.


Example:

  GET /webapi/FileStation/entry.cgi?api=SYNO.FileStation.Favorite&version=2&method=delete&
  path=%22%2Fvideo%2Ffav%22



Response:

No specific response. It returns an empty success response if completed without error.




54                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                                 Synology File Station Official API


 clear_broken
Description:

Delete all broken statuses of favorites.

Availability:

Since version 2.

Request:

No parameters are required.

Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Favorite&version=2&method=clear_broken



Response:

No specific response. It returns an empty success response if completed without error.


 edit
Description:

Edit a favorite name.

Availability:

Since version 2.

Request:

                                                                                         Default
     Parameter                          Description                          Value                   Availability
                                                                                          Value

                    A folder path starting with a shared folder is
     path                                                                    String     (None)       2 and later
                    edited from a user's favorites.

     name           New favorite name.                                       String     (None)       2 and later


Example:

  GET /webapi/FileStation/entry.cgi?api=SYNO.FileStation.Favorite&version=2&method=edit&
  path=%22%2Fvideo%2Ffav%22&name=%22my_video%22



Response:

No specific response. It returns an empty success response if completed without error.


 replace_all
Description:

Replace multiple favorites of folders to the existing user's favorites.




55                                                                    Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API


Availability:

Since version 2.

Request:

                                                                                             Default
     Parameter                           Description                             Value                       Availability
                                                                                              Value

                     One or more folder paths starting with a shared
                     folder, separated by a comma "," and around the
                     brackets is added to the user's favorites. The
     Path            number of paths must be the same as the number              String      (None)          2 and later
                     of favorite names in the name parameter. The first
                     path parameter corresponds to the first name
                     parameter.

                     One or more new favorite names, separated by a
                     comma "," and around the brackets. The number
     Name            of favorite names must be the same as the
                                                                                 String      (None)          2 and later
                     number of folder paths in the path parameter.
                     The first name parameter corresponding to the
                     first path parameter.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Favorite&version=1&method=replace_all&
  path=%5B%22%2Fvideo%22%2C%22%2Fvideo%2Ffav%22%5D&name=%5B%22all_video%22%2C%22my_video%22%5D



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code

     Code                                                    Description

     800         A folder path of favorite folder is already added to user's favorites.

     801         A name of favorite folder conflicts with an existing folder path in the user's favorites.

     802         There are too many favorites to be added.




56                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API




SYNO.FileStation.Thumb
Description
Get a thumbnail of a file.

Note:

  1. Supported image formats: jpg, jpeg, jpe, bmp, png, tif, tiff, gif, arw, srf, sr2, dcr, k25, kdc, cr2, crw, nef, mrw,
     ptx, pef, raf, 3fr, erf, mef, mos, orf, rw2, dng, x3f, heic, raw.
  2. Supported video formats in an indexed folder: 3gp, 3g2, asf, dat, divx, dvr-ms, m2t, m2ts, m4v, mkv, mp4,
     mts, mov, qt, tp, trp, ts, vob, wmv, xvid, ac3, amr, rm, rmvb, ifo, mpeg, mpg, mpe, m1v, m2v, mpeg1, mpeg2,
     mpeg4, ogv, webm, flv, f4v, avi, swf, vdr, iso, hevc.
  3. Video thumbnails exist only if video files are placed in the "photo" shared folder or users' home folders.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 get
Description:

Get a thumbnail of a file.

Availability:

Since version 2.

Request:




57                                                                       Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API


                                                                                       Default
     Parameter                 Description                       Value                            Availability
                                                                                        Value

     path            A file path starting with a
                                                       String                      (None)         2 and later
                     shared folder.

                     Optional. Return different size
                     thumbnail.
                     Size Options:
                     small: small-size thumbnail.
     size                                              small, medium, large
                     medium: medium-size                                           small          2 and later
                                                       or original
                     thumbnail.
                     large: large-size thumbnail.
                     original: original-size
                     thumbnail.

                     Optional. Return rotated
                     thumbnail.
                     Rotate Options:
     rotate          0: Do not rotate.
                                                       0, 1, 2, 3, 4               0              2 and later
                     1: Rotate 90°.
                     2: Rotate 180°.
                     3: Rotate 270°.
                     4: Rotate 360°.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Thumb&version=2&method=get&path=%22%2Fphoto%2Ftest.jpg%22



Response:

Image binary data.


API Error Code
Standard HTTP status codes.

For example, 404 Not Found.




58                                                                 Copyright © Synology Inc. All Rights Reserved.
                                                                                      Synology File Station Official API




SYNO.FileStation.DirSize
Description
Get the accumulated size of files/folders within folder(s).

This is a non-blocking API. You need to start it with the start method. Then, you should poll requests with the
status      method to get progress status or make a request with stop method to cancel the operation.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 start
Description:

Start to calculate size for one or more file/folder paths.

Availability:

Since version 2.

Request:

                                                                                             Default
     Parameter                            Description                           Value                        Availability
                                                                                              Value

                       One or more file/folder paths starting with a shared
     path              folder for calculating cumulative size, separated by     String       (None)          2 and later
                       a comma "," and around the brackets.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.DirSize&version=2&method=start&
  path=%5B%22%2Fdownload%2F2013Q1Enhencement%22%5D



Response:

<data>      object definitions:

      Parameter              Type                             Description                                  Availability

     taskid                String        A unique ID for the size calculating task.                    2


Example:




59                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API


  {
       "taskid": "51CBD7CD5C76E461"
  }




 status
Description:

Get the status of the size calculating task.

Availability:

Since version 2.

Request:

                                                                                          Default
     Parameter                         Description                           Value                      Availability
                                                                                           Value

                     A unique ID for the task which is obtained from
     taskid                                                                  String      (None)         2 and later
                      start method.



Example:

  GET /webapi/FileStation/entry.cgi?api=SYNO.FileStation.DirSize&version=2&method=status&
  taskid=%2251CBD7CD5C76E461%22



Response:

<data>    object definitions:

       Parameter                Type                           Description                            Availability

     finished               Boolean      If the task is finished or not.                            2

     num_dir                Integer      Number of directories in the queried path(s).              2

     num_file               Integer      Number of files in the queried path(s).                    2

     total_size             Integer      Accumulated byte size of the queried path(s).              2


Example:

  {
        "finished": true,
        "num_dir": 3,
        "num_file": 104,
        "total_size": 29973265
  }




 stop
Description:

Stop the calculation.




60                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API


Availability:

Since version 2.

Request:

                                                                                       Default
     Parameter                       Description                           Value                    Availability
                                                                                        Value

     tasked        A unique ID for the task which is obtained from
                                                                           String     (None)        2 and later
                    start method.



Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.DirSize&version=2&method=stop&taskid=%2251CBD7CD5C76E461%22



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code
No specific API error codes.




61                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API




SYNO.FileStation.MD5
Description
Get MD5 of a file.

This is a non-blocking API. You need to start it with the start method. Then, you should poll requests with
status   method to get the progress status, or make a request with the stop method to cancel the operation.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 start
Description:

Start to get MD5 of a file.

Availability:

Since version 2.

Request:

                                                                                       Default
     Parameter                          Description                         Value                      Availability
                                                                                        Value

                     A file path starting with a shared folder for
     file_path                                                             String     (None)           2 and later
                     calculating MD5 value.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.MD5&version=2&method=start&
  file_path=%22%2Fdownload%2Fdownload.zip%22



Response:

<data>   object definitions:

     Parameter         Type                                Description                             Availability

     taskid           String      A unique ID for the task for the MD5 calculation task.           2


Example:




62                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API


  {
       "taskid": "51CBD95028B22AED"
  }




 status
Description:

Get the status of the MD5 calculation task.

Availability:

Since version 1

Request:

                                                                                          Default
     Parameter                          Description                           Value                       Availability
                                                                                           Value

                      A unique ID for the task which is obtained from
     taskid                                                                   String     (None)           2 and later
                       start method.



Example:

  GET /webapi/FileStation/entry.cgi?api=SYNO.FileStation.MD5&version=2&
  method=status&taskid=%2251CBD95028B22AED%22



Response:

<data>     object definitions:

      Parameter                  Type                         Description                               Availability

     finished              Boolean          Check if the task is finished or not.                   2

     md5                   String           MD5 of the requested file.                              2


Example:

  {
       "finished": true,
       "md5": "6336c5a59aa63dd2042783f88e15410a"
  }




 stop
Description:

Stop calculating the MD5 of a file.

Availability:

Since version 23

Request:




63                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API


                                                                                      Default
     Parameter                      Description                           Value                    Availability
                                                                                       Value

     taskid       A unique ID for the task which is obtained from
                                                                          String     (None)        2 and later
                   start method.



Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.MD5&version=2&method=stop&taskid=%2251CBD95028B22AED%22



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code
No specific API error codes.




64                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API




SYNO.FileStation.CheckPermission
Description
Check if a logged-in user has permission to do file operations on a given folder/file.


Overview
Availability: Since DSM 6.0

Version: 3


Method

 write
Description:

Check if a logged-in user has write permission to create new files/folders in a given folder.

Availability:

Since version 3.

Request:

                                                                                         Default
      Parameter                         Description                         Value                   Availability
                                                                                          Value

     path              A folder path starting with a shared folder to
                                                                           String        (None)     3 and later
                       check write permission.

     filename          A filename you want to write to given path          String        (None)     3 and later

                       Optional. The value could be one of
                       following:
                       "true": overwrite the destination file if one
     overwrite         exists.
                                                                           Boolean       (None)     3 and later
                       "false": skip if the destination file exists.
                       Note: when it's not specified as true or false,
                       it will be responded with error when the
                       destination file exists.

                       Optional. If set to "true", the permission will
     create_only       be allowed when there is non-existent               Boolean       true       3 and later
                       file/folder.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.CheckPermission&version=3&method=write&path=%22%2Fdownload%22&
  filename=%22test.zip%22&create_only=true



Response:

The request will get error response if no write permission for the specified path.




65                                                                   Copyright © Synology Inc. All Rights Reserved.
                                          Synology File Station Official API


API Error Code
No specific API error codes.




66                             Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API




SYNO.FileStation.Upload
Description
Upload a file.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 upload
Description:

Upload a file by RFC 1867, http://tools.ietf.org/html/rfc1867.

Note that each parameter is passed within each part but binary file data must be the last part.

Availability:

Since version 2.

Request:




67                                                                 Copyright © Synology Inc. All Rights Reserved.
                                                                                 Synology File Station Official API


                                                                                        Default
       Parameter                       Description                         Value                     Availability
                                                                                         Value

                          A destination folder path starting with
     path                 a shared folder to which files can be         String          (None)       2 and later
                          uploaded.

     create_parents       Create parent folder(s) if none exist.        Boolean         (None)       2 and later

                          Optional. The value could be one of
                          following:
                          Version 2:
                             true : overwrite the destination file
                          if one exists.
                             false : skip the upload if the
                          destination file exists.                      Version 2:
                          Version 3:                                    true / false
     overwrite              overwrite: overwrite the destination        / (None)        (None)       2 and later
                          file if one exists.                           Version 3:
                            skip: skip the upload if the                String
                          destination file exists.

                          Note: when it's not specified as
                           true (overwrite) or false (skip),
                          the upload will be responded with
                          error when the destination file exists.

                                                                        Linux
                          Optional. Set last modify time of the
     mtime                                                              timestamp
                          uploaded file, unit: Linux timestamp                          (None)       2 and later
                                                                        in
                          in millisecond.
                                                                        millisecond

                                                                        Linux
                          Optional. Set the create time of the
     crtime                                                             timestamp
                          uploaded file, unit: Linux timestamp                          (None)       2 and later
                                                                        in
                          in millisecond.
                                                                        millisecond

                                                                        Linux
                          Optional. Set last access time of the
     atime                                                              timestamp
                          uploaded file, unit: Linux timestamp                          (None)       2 and later
                                                                        in
                          in millisecond.
                                                                        millisecond

     filename (file                                                     Binary
     part)                File content. Must be the last part.                          (None)       2 and later
                                                                        data

Note: Linux timestamp in millisecond, defined as the number of milliseconds that have elapsed since 00:00:00
Coordinated Universal Time (UTC), Thursday, 1 January 1970.

Example:




68                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                          Synology File Station Official API


 POST /webapi/entry.cgi



 …


 Content-Length:20326728


 Content-type: multipart/form-data, boundary=AaB03x




 \--AaB03x


 content-disposition: form-data; name="api"




 SYNO.FileStation.Upload


 \--AaB03x


 content-disposition: form-data; name="version"




 2


 \--AaB03x


 content-disposition: form-data; name="method"




 upload


 \--AaB03x


 content-disposition: form-data; name="path"




 /upload/test


 \--AaB03x


 content-disposition: form-data; name="create_parents"




 true


 \--AaB03x


 content-disposition: form-data; name="file"; filename="file1.txt"


 Content-Type: application/octet-stream




 ... contents of file1.txt ...


 \--AaB03x--



Response:




69                                                             Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API


No specific response. It returns an empty success response if completed without error.


API Error Code

     Code                                                 Description

             There is no Content-Length information in the HTTP header or the received size doesn't match
     1800
             the value of Content-Length information in the HTTP header.

     1801    Wait too long, no date can be received from client (Default maximum wait time is 3600 seconds).

     1802    No filename information in the last part of file content.

     1803    Upload connection is cancelled.

     1804    Failed to upload oversized file to FAT file system.

     1805    Can't overwrite or skip the existing file, if no overwrite parameter is given.




70                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                     Synology File Station Official API




SYNO.FileStation.Download
Description
Download file(s)/folder(s).


Overview
Availability: Since DSM 6.0

Version: 2


Method

 download
Description:

Download files/folders. If only one file is specified, the file content is responded. If more than one file/folder is
given, binary content in ZIP format which they are compressed to is responded.

Availability:

Since version 2.

Request:

                                                                                            Default
     Parameter                         Description                            Value                       Availability
                                                                                             Value

                    One or more file/folder paths starting with a
                    shared folder to be downloaded, separated by
     path           a comma "," and around the brackets. When               String          (None)        2 and later
                    more than one file is to be downloaded,
                    files/folders will be compressed as a zip file.

                    Mode used to download files/folders, value
                    could be:
                    "open": try to trigger the application, such as a
                    web browser, to open it. Content-Type of the
                    HTTP header of the response is set to MIME
     mode           type according to file extension.                       open or
                                                                                            open          2 and later
                    "download": try to trigger the application, such        download
                    as a web browser, to download it. Content-
                    Type of the HTTP header of response is set to
                    application/octet-stream and Content-
                    Disposition of the HTTP header of the
                    response is set to attachment.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Download&version=2&method=download&
  path=%5B%22%2Ftest%2FITEMA_20445972-0.mp3%22%5D&mode=%22open%22



Response:



71                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                          Synology File Station Official API


The file content.


API Error Code
No specific API error codes.

Note: If mode parameter is set to open value, the status code “404 Not Found” of the HTTP header is responded
when an error occurs.




72                                                             Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API




SYNO.FileStation.Sharing
Description
Generate a sharing link to share files/folders with other people and perform operations on sharing link(s).


Overview
Availability: Since DSM 6.0

Version: 3


Method

 getinfo
Description:

Get information of a sharing link by the sharing link ID.

Availability:

Since version 3.

Request:

      Parameter                    Description                 Value        Default Value          Availability

     id                 A unique ID of a sharing link.        String       (None)                 3 and later


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Sharing&version=3&method=getinfo&id=%22pHTBKQf9%22



Response:

Returned <data> object is a <Sharing_Link> object (defined in the Response Objects section).

Example:

  {
          "date_available": "0",
          "date_expired": "0",
          "has_password": false,
          "id": "pHTBKQf9",
          "isFolder": false,
          "link_owner": "admin",
          "name": "ITEMA_20448251-0.mp3",
          "path": "/test/ITEMA_20448251-0.mp3",
          "status": "valid",
          "url": "http://myds.com:5000/fbsharing/pHTBKQf9"
  }




73                                                                 Copyright © Synology Inc. All Rights Reserved.
                                                                                 Synology File Station Official API


 list
Description:

List user's file sharing links.

Availability:

Since version 1.

Request:

                                                                                        Default
        Parameter                       Description                     Value                        Availability
                                                                                         Value

                              Optional. Specify how many
     offset                   sharing links are skipped
                                                                   Integer              0            3 and later
                              before beginning to return
                              listed sharing links.

                              Optional. Number of sharing
     limit                    links requested. 0 means to list     Integer              0            3 and later
                              all sharing links.

                              Optional. Specify information of
                              the sharing link to sort on.
                              Options include:
                              id: a unique ID of sharing a
                              file/folder.
                              name: file name.
                              isFolder: if it's a folder or not.   name, isFolder,
                              path: file path.                     path,
                              date_expired: the expiration         date_expired,
     sort_by                  date for the sharing link.           date_available,
                                                                                        (None)       3 and later
                              date_available: the available        status,
                              date for the sharing link            has_password,
                              becomes effective.                   id, url or
                              status: the link accessibility       link_owner
                              status.
                              has_password: If the sharing
                              link is protected or not.
                              url: a URL of a sharing link.
                              link_owner: the user name of
                              the sharing link owner.

                              Optional. Specify to sort
                              ascending or to sort
     sort_direction           descending.
                                                                   asc or desc          asc          1 and later
                              Options include:
                              asc: sort ascending.
                              desc: sort descending.

                              Optional. If set to false, the
                              data will be retrieved from
                              cache database rapidly. If set
     force_clean              to true, all sharing information
                                                                   Boolean              false        1 and later
                              including sharing statuses and
                              user name of sharing owner
                              will be synchronized. It
                              consumes some time.


Example:




74                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API


  GET /webapi/entry.cgi?api=SYNO.FileStation.Sharing&version=3&method=list&offset=0&limit=10



Response:

<data>      object definitions:

      Parameter                     Type                             Description                        Availability

     total                Integer                     Total number of sharing links.                3

     offset               Integer                     Requested offset.                             3

     links                 <JSON-Style Array>         Array of <Sharing_Link> object.               3


Example:

  {
       "links": [
              {
                  "date_available": "0",
                  "date_expired": "0",
                  "has_password": false,
                  "id": "pHTBKQf9",
                  "isFolder": false,
                  "link_owner": "admin",
                  "name": "ITEMA_20448251-0.mp3",
                  "path": "/test/ITEMA_20448251-0.mp3",
                  "status": "valid",
                  "url": "http://myds.com:5000/fbsharing/pHTBKQf9"
              }
       ],
       "offset": 0,
       "total": 1
  }




 create
Description:

Generate one or more sharing link(s) by file/folder path(s).

Availability:

Since version 3.

Request:




75                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                            Synology File Station Official API


                                                                                                   Default
          Parameter                                Description                        Value                       Availability
                                                                                                    Value

                                  One or more file/folder paths with which to
     path                         generate sharing links, separated by                String       (None)         3 and later
                                  commas ",".

                                  Optional The password for the sharing link
     password                     when accessing it. The max password                 String       (None)         3 and later
                                  length are 16 characters.

                                  Optional. The expiration date for the
                                  sharing link, written in the format YYYY-
                                                                                      YYYY-
     date_expired                 MM-DD. When set to 0 (default), the
                                                                                      MM-          0              3 and later
                                  sharing link is permanent.
                                                                                      DD
                                  Note: SHOULD put the double quote
                                  outside expiration date.

                                  Optional. The available date for the
                                  sharing link to become effective, written in
                                  the format YYYY-MM-DD. When set to 0                YYYY-
     date_available               (default), the sharing link is valid                MM-          0              3 and later
                                  immediately after creation.                         DD
                                  Note: SHOULD put the double quote
                                  outside available date.

Note: date of date_expired and date_available parameter is based on user's DS date.

Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Sharing&version=3&method=create&
  path=%22%2Ftest%2FITEMA_20445972-0.mp3%22&date_expired%222021-12-21%22



Response:

<data>      object definitions:

      Parameter                        Type                                   Description                        Availability

     links                    <JSON-Style Array>             Array of <Shared_Link> object.                  3

\ object definition:

     Member            Type                                      Description                                      Availability

     path           String          A file/folder path of the sharing link.                                       3

     url            String          A created URL of the sharing link.                                            3

     id             String          A created unique ID of the sharing link.                                      3

                                    Base64-encoded image of QR code describing the URL of the
     qrcode         String                                                                                        3
                                    sharing link.

     error                          0 for creating it successfully, otherwise is the error code for failed
                    Integer                                                                                       3
                                    to create it.


Example:




76                                                                            Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API


  {
          "links": [
              {
                  "error": 0,
                  "id": "y4LmvpaX",
                  "path": "/test/ITEMA_20445972-0.mp3",
                  "qrcode": "iVBORw0KGgoAAAANSUh...",
                  "url": "http://myds.com:5000/fbsharing/y4LmvpaX"
              }
          ]
  }




 delete
Description:

Delete one or more sharing links.

Availability:

Since version 3.

Request:

                                                                                        Default
     Parameter                           Description                         Value                  Availability
                                                                                         Value

                       Unique IDs of file sharing link(s) to be deleted,
     Id                                                                      String     (None)      3 and later
                       separated by commas "," and around the brackets.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Sharing&version=3&method=delete&id=%22y4LmvpaX%22



Response:

Returns an empty success response if completed without error; otherwise returns error object array contains
failed IDs.


 clear_invalid
Description:

Remove all expired and broken sharing links.

Availability:

Since version 3.

Request:

No parameters are required.

Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Sharing&version=3&method=clear_invalid




77                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                                      Synology File Station Official API


Response:

No specific response. It returns an empty success response if completed without error.


 edit
Description:

Edit sharing link(s).

Availability:

Since version 1.

Request:

                                                                                              Default
          Parameter                           Description                          Value                  Availability
                                                                                               Value

                              Unique ID(s) of sharing link(s) to edit,
     id                       separated by a comma, "," and around                Integer     (None)      3 and later
                              the brackets.

                              Optional. If empty string is set, the
     password                 password is removed. The max length of              String      (None)      3 and later
                              the password is 16 characters.

                              Optional. The expiration date for the
                                                                                  YYYY-
                              sharing link, using format YYYY-MM-DD.
     date_expired                                                                 MM-         (None)      3 and later
                              When set to 0 (default), the sharing link is
                                                                                  DD
                              permanent.

                              Optional. The available date for the
                              sharing link becomes effective, using               YYYY-
     date_available           format YYYY-MM-DD. When set to 0                    MM-         (None)      3 and later
                              (default), the sharing link is valid right          DD
                              after creation.

Note: date of date_expired and date_available parameter is based on user's DiskStation date.

Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Sharing&version=3&method=edit&id=%22y4LmvpaX%22&
  password=%22123%22



Response:

No specific response. It returns an empty success response if completed without error.



Response Objects
<Sharing_Link>     object definition:




78                                                                         Copyright © Synology Inc. All Rights Reserved.
                                                                                       Synology File Station Official API


           Member              Type                               Description                              Availability

     id                      String         A unique ID of a sharing link.                                 3

     url                     String         A URL of a sharing link.                                       3

     link_owner              String         A user name of a sharing link owner.                           3

     path                    String         A file or folder path of a sharing link.                       3

     isFolder                String         Whether the sharing link is for a folder.                      3

     has_password            Boolean        Whether the sharing link has password.                         3

                                            The expiration date of the sharing link in the format
     date_expired            String         YYYY-MM-DD. If the value is set to 0, the link will be         3
                                            permanent.

                                            The date when the sharing link becomes active in the
     date_available          String         format YYYY-MM-DD. If the value is set to 0, the file          3
                                            sharing link will be active immediately after creation.

                                            The accessibility status of the sharing link might be
                                            one of the following:
                                            valid: the sharing link is active.
     status                                 invalid: the sharing link is not active because the
                             String                                                                        3
                                            available date has not arrived yet.
                                            expired: the sharing link expired.
                                            broken: the sharing link broke due to a change in the
                                            file path or access permission.


API Error Code

      Code                                                     Description

     2000           Sharing link does not exist.

     2001           Cannot generate sharing link because too many sharing links exist.

     2002           Failed to access sharing links.




79                                                                      Copyright © Synology Inc. All Rights Reserved.
                                         Synology File Station Official API




SYNO.FileStation.CreateFolder
Description
Create folders.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 create
Description:

Create folders.

Availability:

Since version 2.

Request:




80                            Copyright © Synology Inc. All Rights Reserved.
                                                                                       Synology File Station Official API


                                                                                              Default
       Parameter                            Description                         Value                      Availability
                                                                                               Value

                             One or more shared folder paths,
                             separated by commas and around
                             brackets. If force_parent is "true," and
                              folder_path does not exist, the
                              folder_path will be created. If
                              force_parent is "false," folder_path
     folder_path                                                              String          (None)       2 and later
                             must exist or a false value will be
                             returned. The number of paths must be
                             the same as the number of names in the
                              name parameter. The first folder_path
                             parameter corresponds to the first name
                             parameter.

                             One or more new folder names,
                             separated by commas "," and around
                             brackets. The number of names must be
     name                    the same as the number of folder paths           String          (None)       2 and later
                             in the folder_path parameter. The first
                              name parameter corresponding to the
                             first folder_path parameter.

                             Optional.
                              true : no error occurs if a folder exists
     force_parent                                                             Boolean         false        2 and later
                             and create parent folders as needed.
                              false : parent folders are not created.

                             Optional. Additional requested file
                             information, separated by commas ","
                             and around brackets. When an additional
                             option is requested, responded objects
                             will be provided in the specified
                             additional option.
                             Options include:                                 real_path,
                             real_path: return a real path in volume.         size,
     additional              size: return file byte size.                     owner,
                                                                                              (None)       2 and later
                             owner: return information about file             time,
                             owner including user name, group name,           perm or
                             UID and GID.                                     type
                             time: return information about time
                             including last access time, last modified
                             time, last change time and create time.
                             perm: return information about file
                             permission.
                             type: return a file extension.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.CreateFolder&version=2&method=create&
 folder_path=%5B%22%2Fvideo%22%5D&name=%5B%22test%22%5D



Response:

<data>      object definitions:

     Parameter               Type                                   Description                            Availability

     folders            <JSON-Style           Array of <file> objects about file information of a
                       Array>                                                                              2 and later
                                              new folder path.

<file>      object definition:



81                                                                        Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API


Same as definition in SYNO.FileStation.List API with getinfo method.

Example:

  {
       "folders": [
             {
                 "isdir": true,
                 "name": "test",
                 "path": "/video/test"
             }
       ]
  }




API Error Code

      Code                                                 Description

     1100        Failed to create a folder. More information in <errors> object.

     1101        The number of folders to the parent folder would exceed the system limitation.




82                                                                  Copyright © Synology Inc. All Rights Reserved.
                                         Synology File Station Official API




SYNO.FileStation.Rename
Description
Rename a file/folder.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 rename
Description:

Rename a file/folder.

Availability:

Since version 2.

Request:




83                            Copyright © Synology Inc. All Rights Reserved.
                                                                                          Synology File Station Official API


                                                                                                 Default
       Parameter                               Description                         Value                       Availability
                                                                                                  Value

                                 One or more paths of files/folders to be
                                 renamed, separated by commas "," and
                                 around brackets. The number of paths
     path                        must be the same as the number of               String          (None)        2 and later
                                 names in the name parameter. The first
                                  path parameter corresponds to the
                                 first name parameter.

                                 One or more new names, separated by
                                 commas "," and around brackets. The
                                 number of names must be the same as
     name                        the number of folder paths in the path          String          (None)        2 and later
                                 parameter. The first name parameter
                                 corresponding to the first path
                                 parameter.

                                 Optional. Additional requested file
                                 information, separated by commas ","
                                 and around brackets. When an
                                 additional option is requested,
                                 responded objects will be provided in
                                 the specified additional option.
                                 Options include:
                                                                                 real_path,
                                 real_path: return a real path in volume.
                                                                                 size,
     additional                  size: return file byte size.
                                                                                 owner,          (None)        2 and later
                                 owner: return information about file
                                                                                 time,perm
                                 owner including user name, group
                                                                                 or type
                                 name, UID and GID.
                                 time: return information about time
                                 including last access time, last modified
                                 time, last change time and create time.
                                 perm: return information about file
                                 permission.
                                 type: return a file extension.

                                 Optional. A unique ID for the search
     search_taskid               task which is obtained from start
                                                                                 String          (None)        2 and later
                                 method. It is used to update the
                                 renamed file in the search result.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Rename&version=2&method=rename&
  path=%5B%%222Fvideo%2Ftest%22%5D&name=%5B%22test2%22%5D



Response:

<data>      object definitions:

      Parameter                           Type                               Description                     Availability

     files                   <JSON-Style Array>                 Array of <file> objects.                   2 and later

<file>      object definition:

Same as definition in SYNO.FileStation.List API with getinfo method.

Example:




84                                                                           Copyright © Synology Inc. All Rights Reserved.
                                                                                Synology File Station Official API


 {
       "files": [
            {
                "isdir": true,
                "name": "test2",
                "path": "/video/test2"
            }
       ]
 }




API Error Code

       Code                                                Description

     1200           Failed to rename it. More information in <errors> object.




85                                                                Copyright © Synology Inc. All Rights Reserved.
                                                                            Synology File Station Official API




SYNO.FileStation.CopyMove
Description
Copy/move file(s)/folder(s).

This is a non-blocking API. You need to start to copy/move files with start method. Then, you should poll
requests with status method to get the progress status, or make a request with stop method to cancel the
operation.


Overview
Availability: Since DSM 6.0

Version: 3


Method

 start
Description:

Start to copy/move files.

Availability:

Since version 3.

Request:




86                                                               Copyright © Synology Inc. All Rights Reserved.
                                                                                          Synology File Station Official API


                                                                                                  Default
            Parameter                             Description                         Value                     Availability
                                                                                                   Value

                                     One or more copied/moved
     path                            file/folder path(s) starting with a
                                                                                     String       (None)        3 and later
                                     shared folder, separated by
                                     commas "," and around brackets.

     dest_folder_path                A destination folder path where
                                                                                     String       (None)        3 and later
                                     files/folders are copied/moved.

                                     Optional. true : overwrite all
                                     existing files with the same name.
                                      false : skip all existing files with
                                                                                     true,
     overwrite                       the same name.
                                                                                     false,       (None)        3 and later
                                     Note: do not overwrite or skip
                                                                                     (None)
                                     existed files. If there is any existing
                                     files, an error occurs (error code:
                                     1003).

                                     Optional. true : move
     remove_src                      filess/folders. false : copy                    Boolean      false         3 and later
                                     files/folders

                                     Optional. true : calculate the
                                     progress by each moved/copied file
                                     within sub-folder. false : calculate
     accurate_progress               the progress by files which you give            Boolean      true          3 and later
                                     in path parameters. This calculates
                                     the progress faster, but is less
                                     precise.

                                     Optional. A unique ID for the search
                                     task which is obtained from
     search_taskid                   SYNO.FileSation.Search API with                 String       (None)        3 and later
                                      start method. This is used to
                                     update the search result.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.CopyMove&version=3&method=start&
  path=%5B%22%2Fvideo%2Ftest.avi%22%5D&dest_folder_path=%22%2Fvideo%2Ftest%22



Response:

<data>      object definitions:

      Parameter                   Type                            Description                                Availability

     taskid                 String           A unique ID for the copy/move task.                           3 and later


Example:

  {
       "taskid": "FileStation_51D00B7912CDE0B0"
  }




 status
Description:




87                                                                             Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API


Get the copying/moving status.

Availability:

Since version 3.

Request:

                                                                                             Default
     Parameter                              Description                          Value                  Availability
                                                                                              Value

     taskid            A unique ID for the copy/move task which is
                                                                                 String      (None)     3 and later
                       obtained from start method.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.CopyMove&version=3&method=status&
  taskid=%22FileStation_51D00B7912CDE0B0%22



Response:

<data>      object definitions:

         Parameter                 Type                             Description                         Availability

                                                If accurate_progress parameter is true , byte
     processed_size                             sizes of all copied/moved files will be
                                  Integer                                                               3 and later
                                                accumulated. If false , only byte sizes of the file
                                                you give in path parameter is accumulated.

                                                If accurate_progress parameter is true , the
                                                value indicates total byte sizes of files including
                                                subfolders will be copied/moved. If false , it
     total                        Integer       indicates total byte sizes of files you give in path    3 and later
                                                parameter excluding files within subfolders.
                                                Otherwise, when the total number is calculating,
                                                the value is -1.

     path                                       A copying/moving path which you give in path
                                  String                                                                3 and later
                                                parameter.

     finished                     Boolean       If the copy/move task is finished or not.               3 and later

                                                A progress value is between 0~1. It is equal to
     progress                     Double         processed_size parameter divided by total              3 and later
                                                parameter.

     dest_folder_path                           A destination folder path where files/folders are
                                  String                                                                3 and later
                                                copied/moved.


Example:

  {
       "dest_folder_path": "/video/test",
       "finished": false,
       "path": "/video/test.avi",
       "processed_size": 1057,
       "progress": 0.01812258921563625,
       "total": 58325
  }




88                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                                 Synology File Station Official API


 stop
Description:

Stop a copy/move task.

Availability:

Since version 3.

Request:

                                                                                         Default
     Parameter                           Description                          Value                   Availability
                                                                                          Value

                     A unique ID for the copy/move task which is
     taskid                                                                   String     (None)       3 and later
                     obtained from start method.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.CopyMove&version=1&method=stop&
  taskid=%22FileStation_51D00B7912CDE0B0%22



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code

     Code                                                  Description

     1000       Failed to copy files/folders. More information in <errors> object.

     1001       Failed to move files/folders. More information in <errors> object.

     1002       An error occurred at the destination. More information in <errors> object.

     1003       Cannot overwrite or skip the existing file because no overwrite parameter is given.

                File cannot overwrite a folder with the same name, or folder cannot overwrite a file with the same
     1004
                name.

     1006       Cannot copy/move file/folder with special characters to a FAT32 file system.

     1007       Cannot copy/move a file bigger than 4G to a FAT32 file system.




89                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                               Synology File Station Official API




SYNO.FileStation.Delete
Description
Delete file(s)/folder(s).

There are two methods; one is a non-blocking method; and the other is a blocking method. With the non-blocking
method, you can start the deletion operation using the start method. Then, you should poll a request with the
status   method to get more information or make a request with the stop method to cancel the operation. With
the blocking method, you can directly make requests with delete method to delete files/folders, but the
response is not returned until the delete operation is completed.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 start
Description:

Delete file(s)/folder(s).

This is a non-blocking method. You should poll a request with status method to get more information or make a
request with stop method to cancel the operation.

Availability:

Since version 2.

Request:




90                                                                  Copyright © Synology Inc. All Rights Reserved.
                                                                                      Synology File Station Official API


                                                                                              Default
            Parameter                           Description                       Value                     Availability
                                                                                               Value

                                    One or more deleted file/folder
     path                           paths starting with a shared folder,
                                                                                 String       (None)        2 and later
                                    separated by commas "," and
                                    around brackets.

                                    Optional. true : calculates the
                                    progress of each deleted file with
                                    the sub-folder recursively. false :
                                    calculates the progress of files
     accurate_progress              which you give in path
                                                                                 Boolean      true          2 and later
                                    parameters. The latter is faster than
                                    recursively, but less precise.
                                    Note: Only non-blocking methods
                                    suits using the status method to
                                    get progress.

                                    Optional. true : Recursively delete
                                    files within a folder. false : Only
     recursive                      delete first-level file/folder. If a
                                                                                 Boolean      true          2 and later
                                    deleted folder contains any file, an
                                    error occurs because the folder
                                    can't be directly deleted.

                                    Optional. A unique ID for the search
     search_taskid                  task which is obtained from start
                                                                                 String       (None)        2 and later
                                    method. It's used to delete the file in
                                    the search result.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Delete&version=2&method=start&path=%22%2Fvideo%2Fdel_folder%22



Response:

<data>      object definitions:

       Parameter                  Type                          Description                             Availability

     taskid                   String          A unique ID for the delete task.                       2 and later


Example:

  {
       "taskid": "FileStation_51CEC9C979340E5A"
  }




 status
Description:

Get the deleting status.

Availability:

Since version 2.




91                                                                         Copyright © Synology Inc. All Rights Reserved.
                                                                                    Synology File Station Official API


Request:

                                                                                               Default
     Parameter                              Description                         Value                    Availability
                                                                                                Value

     taskid            A unique ID for the delete task which is obtained
                                                                                String      (None)       2 and later
                       from start method.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Delete&version=2&method=status&
  taskid=%22FileStation_51CEC9C979340E5A%22



Response:

<data>      object definitions:

         Parameter                 Type                            Description                           Availability

                                               If accurate_progress parameter is true , the
     processed_num                             number of all deleted files will be accumulated. If
                                  Integer                                                                2 and later
                                                false , only the number of file you give in path
                                               parameter is accumulated.

                                               If accurate_progress parameter is true , the value
                                               indicates how many files including subfolders will
     total                        Integer      be deleted. If false , it indicates how many files        2 and later
                                               you give in path parameter. When the total
                                               number is calculating, the value is -1.

     path                         String       A deletion path which you give in path parameter.         2 and later

     processing_path                           A deletion path which could be located at a
                                  String                                                                 2 and later
                                               subfolder.

     finished                     Boolean      Whether or not the deletion task is finished.             2 and later

                                               Progress value whose range between 0~1 is equal
     progress                     Double       to processed_num parameter divided by total               2 and later
                                               parameter.


Example:

  {
       "finished": false,
       "path": "/video/1000",
       "processed_num": 193,
       "processing_path": "/video/1000/509",
       "progress": 0.03199071809649467,
       "total": 6033
  }




 stop
Description:

Stop a delete task.

Availability:




92                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API


Since version 2.

Request:

                                                                                          Default
     Parameter                         Description                             Value                   Availability
                                                                                           Value

     taskid        A unique ID for the deletion task which is
                                                                               String     (None)       2 and later
                   obtained from start method.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Delete&version=2&method=stop&
  taskid=%22FileStation_51CEC9C979340E5A%22



Response:

No specific response. It returns an empty success response if completed without error.


 delete
Description:

Delete files/folders. This is a blocking method. The response is not returned until the deletion operation is
completed.

Availability:

Since version 2.

Request:

                                                                                           Default
       Parameter                         Description                           Value                   Availability
                                                                                            Value

                          One or more deleted file/folder path(s)
     path                 starting with a shared folder, separated            String       (None)      2 and later
                          by commas "," and around brackets.

                          Optional. true : Recursively delete files
                          within a folder. false : Only delete first-
     recursive            level file/folder. If a deleted folder
                                                                              Boolean      true        2 and later
                          contains any file, an error will occur
                          because the folder can't be directly
                          deleted.

                          Optional. A unique ID for the search task
     search_taskid        which is obtained from start method.
                                                                              Boolean      (None)      2 and later
                          It's used to delete the file in the search
                          result.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Delete&version=1&method=delete&path=%22%2Fvideo%2Fdel_folder%22



Response:

No specific response. It returns an empty success response if completed without error.




93                                                                      Copyright © Synology Inc. All Rights Reserved.
                                                                            Synology File Station Official API


API Error Code

      Code                                             Description

     900     Failed to delete file(s)/folder(s). More information in <errors> object.




94                                                              Copyright © Synology Inc. All Rights Reserved.
                                                                                     Synology File Station Official API




SYNO.FileStation.Extract
Description
Extract an archive and perform operations on archive files.

Note: Supported extensions of archives: zip, gz, tar, tgz, tbz, bz2, rar, 7z, iso.


Overview
Availability: Since DSM 6.0

Version: 2


Method

 start
Description:

Start to extract an archive. This is a non-blocking method. You need to start to extract files with start method.
Then, you should poll requests with status method to get the progress status, or make a request with the stop
method to cancel the operation.

Availability:

Since version 2.

Request:




95                                                                    Copyright © Synology Inc. All Rights Reserved.
                                                                                     Synology File Station Official API


                                                                                           Default
         Parameter                    Description                       Value                             Availability
                                                                                            Value

                                A file path of an archive
     file_path                  to be extracted, starting      String                     (None)          2 and later
                                with a shared folder

                                A destination folder
                                path starting with a
     dest_folder_path           shared folder to which         String                     (None)          2 and later
                                the archive will be
                                extracted.

                                Optional. Whether or
     overwrite                  not to overwrite if the
                                                               Boolean                    false           2 and later
                                extracted file exists in
                                the destination folder.

                                Optional. Whether to
     keep_dir                   keep the folder
                                                               Boolean                    true            2 and later
                                structure within an
                                archive.

                                Optional. Whether to
                                create a subfolder with
     create_subfolder           an archive name which          Boolean                    false           2 and later
                                archived files are
                                extracted to.

                                                               DSM supported
                                                               language,
                                Optional. The language         including enu, cht,
                                                                                          DSM
     codepage                   codepage used for              chs, krn, ger, fre,
                                                                                          Codepage        2 and later
                                decoding file name with        ita, spn, jpn, dan,
                                                                                          Setting
                                an archive.                    nor, sve, nld, rus,
                                                               plk, ptb, ptg, hun,
                                                               trk or csy

     password                   Optional. The password
                                                               String                     (None)          2 and later
                                for extracting the file.

                                Optional. Item IDs of
                                archived files used for
                                extracting files within an
     item_id                    archive, separated by a
                                                               Integer                    (None)          2 and later
                                comma ",". Item IDs
                                could be listed by
                                requesting list
                                method.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.Extract&version=2&method=start&
 file_path=%22%2Fdownload%2Fdownload.zip%22&dest_folder_path=%22%2Fdownload%2Fdownload%22&keep_dir=true&
 create_subfolder=true&overwrite=false



Response:

<data>   object definitions:

       Parameter               Type                          Description                               Availability

     taskid                String           A unique ID for the extract task.                      2




96                                                                       Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API


Example:

  {
        "taskid": "FileStation_51CBB59C68EFE6A3"
  }




 status
Description:

Get the extract task status.

Availability:

Since version 2.

Request:

      Parameter                    Description                      Value         Default Value       Availability

     taskid            A unique ID for the extract task.           String        (None)              2 and later


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Compress&version=2&method=status&
  taskid=%22FileStation_51CBB59C68EFE6A3%22



Response:

<data>    object definitions:

         Parameter                Type                             Description                         Availability

     finished                   Boolean        If the task is finished or not.                        2

     progress                   Double         The extract progress expressed in range 0 to 1.        2

     dest_folder_path           String         The requested destination folder for the task.         2


Example:

  {
        "dest_folder_path": "/download/download",
        "finished": false,
        "progress": 0.1
  }




 stop
Description:

Stop the extract task.

Availability:

Since version 2.




97                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API


Request:

                                                                                     Default
     Parameter                         Description                        Value                   Availability
                                                                                      Value

     taskid        A unique ID for the extract task which is obtained
                                                                          String     (None)       2 and later
                   from start method.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Extract&version=2&method=stop&
  taskid=%22FileStation_51CBB59C68EFE6A3%22



Response:

No specific response. It returns an empty success response if completed without error.


 list
Description:

List archived files contained in an archive.

Availability:

Since version 2.

Request:




98                                                                 Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API


                                                                                            Default
       Parameter                     Description                      Value                            Availability
                                                                                             Value

                               An archive file path
     file_path                 starting with a shared       String                      (None)         2 and later
                               folder to list.

                               Optional. Specify how
                               many archived files are
     offset                    skipped before
                                                            Integer                     0              2 and later
                               beginning to return
                               listed archived files in
                               an archive.

                               Optional. Number of
                               archived files
     limit                     requested. -1 indicates      Integer                     -1             2 and later
                               to list all archived files
                               in an archive.

                               Optional. Specify which
                               archived file information
                               to sort on.
                               Options include:
                               name: file name.             name, size,
     sort_by                                                                            name           2 and later
                               size: file size.             pack_size or mtime
                               pack_size: file archived
                               size.
                               mtime: last modified
                               time.

                               Optional. Specify to sort
                               ascending or to sort
     sort_direction            descending.
                                                            asc or desc                 asc            2 and later
                               Options include:
                               asc: sort ascending.
                               desc: sort descending.

                                                            DSM supported
                                                            language, including
                               Optional. The language
                                                            enu, cht, chs, krn,         DSM
                               codepage used for
     codepage                                               ger, fre, ita, spn, jpn,    Codepage       2 and later
                               decoding file name with
                                                            dan, nor, sve, nld,         Setting
                               an archive.
                                                            rus, plk, ptb, ptg, hun,
                                                            trk or csy

                               Optional. The password
     password                                               String                      (None)         2 and later
                               for extracting the file.

                               Optional. Item ID of an
                               archived folder to be
                               listed within an archive.
     item_id                                                Integer                     (None)         2 and later
                               (None) or -1 will list
                               archive files in a root
                               folder within an archive.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.Extract&version=2&method=list&
 file_path=%22%2Fdownload%2Fdownload.zip%22&sortby=%22name%22&sort_direction=%22asc%22&item_id=-1



Response:

<data>   object definitions:



99                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                                      Synology File Station Official API


      Parameter                     Type                               Description                         Availability

  items                 <JSON-Style Array>              Array of <Archive_Item> objects.               2

<Archive_Item Object>     definition:

      Member             Type                                  Description                                 Availability

  itemid               Integer          Item ID of an archived file in an archive.                         2 and later

  name                 String           Filename of an archived file in an archive.                        2 and later

  size                 Integer          Original byte size of an archived file.                            2 and later

  pack_size            Integer          Archived byte size of an archived file.                            2 and later

  mtime                String           Last modified time of an archived file.                            2 and later

  path                 String           Relative path of an archived file within in an archive.            2 and later

  is_dir               Boolean          Whether an archived file is a folder.                              2 and later


Example:

 {
       "items": [
            {
                 "is_dir": false,
                 "item_id": 1,
                 "mtime": "2013-02-03 00:17:12",
                 "name": "ITEMA_20445972-0.mp3",
                 "pack_size": 51298633,
                 "path": "ITEMA_20445972-0.mp3",
                 "size": 51726464
            },
            {
                 "is_dir": false,
                 "item_id": 0,
                 "mtime": "2013-03-03 00:18:12",
                 "name": "ITEMA_20455319-0.mp3",
                 "pack_size": 51434239,
                 "path": "ITEMA_20455319-0.mp3",
                 "size": 51896448
            }
       ],
       "total":2
 }




API Error Code




100                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                                         Synology File Station Official API


      Code                                             Description

  1400       Failed to extract files.

  1401       Cannot open the file as archive.

  1402       Failed to read archive data error

  1403       Wrong password.

  1404       Failed to get the file and dir list in an archive.

  1405       Failed to find the item ID in an archive file.




101                                                           Copyright © Synology Inc. All Rights Reserved.
                                                                            Synology File Station Official API




SYNO.FileStation.Compress
Description
Compress file(s)/folder(s).

This is a non-blocking API. You need to start to compress files with the start method. Then, you should poll
requests with the status method to get compress status, or make a request with the stop method to cancel
the operation.


Overview
Availability: Since DSM 6.0

Version: 3


Method

 start
Description:

Start to compress file(s)/folder(s).

Availability:

Since version 3.

Request:




102                                                              Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API


                                                                                          Default
      Parameter                           Description                    Value                            Availability
                                                                                           Value

                               One or more file paths to be
                               compressed, separated by
  path                         commas "," and around brackets.        String             (None)           3 and later
                               The path should start with a
                               shared folder.

                               A destination file path (including
  dest_file_path               file name) of an archive for the       String             (None)           3 and later
                               compressed archive.

                               Optional. Compress level used,
                               could be one of following values:
                               moderate: moderate compression
                               and normal compression speed.          moderate,
  level                        store: pack files with no              store,
                                                                                         moderate         3 and later
                               compress.                              fastest or
                               fastest: fastest compression           best
                               speed but less compression.
                               best: slowest compression speed
                               but optimal compression.

                               Optional. Compress mode used,
                               could be one of following values:
                               add: Update existing items and
                               add new files. If an archive does
                               not exist, a new one is created.
                               update: Update existing items if
                               newer on the file system and add
                                                                      add, update,
  mode                         new files. If the archive does not
                                                                      refreshen or       add              3 and later
                               exist create a new archive.
                                                                      synchronize
                               refreshen: Update existing items
                               of an archive if newer on the file
                               system. Does not add new files to
                               the archive.
                               synchronize: Update older files in
                               the archive and add files that are
                               not already in the archive.

  format                       Optional. The compress format,
                                                                      zip or 7z          zip              3 and later
                               ZIP or 7z format.

  password                     Optional. The password for the
                                                                      String             (None)           3 and later
                               archive.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.Compress&version=3&method%3Dstart&
 path=%5B%22%2Fdownload%2FITEMA_20455319-0.mp3%22%2C%22%2Fdownload%2FITEMA_20445972-0.mp3%22%5D&
 dest_file_path=%22%2Fdownload%2Fdownload.zip%22%26format%3Dzip



Response:

<data>   object definitions:

      Parameter                Type                            Description                              Availability

  taskid                  String            A unique ID for the compress task.                      1


Example:




103                                                                   Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API


  {
        "taskid": "FileStation_51CBB25CC31961FD"
  }




 status
Description:

Get the compress task status.

Availability:

Since version 3.

Request:

      Parameter                     Description                  Value       Default Value       Availability

  taskid              A unique ID for the compress task.        String      (None)              3 and later


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Compress&version=3&method=status&
  taskid=%22FileStation_51CBB25CC31961FD%22



Response:

<data>    object definitions:

         Parameter                Type                        Description                        Availability

  finished                      Boolean     Whether or not the compress task is finished.       3

  dest_file_path                String      The requested destination path of an archive.       3


Example:

  {
        "dest_file_path": "/download/download.zip",
        "finished": true
  }




 stop
Description:

Stop the compress task.

Availability:

Since version 3.

Request:




104                                                               Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API


                                                                                     Default
  Parameter                          Description                         Value                   Availability
                                                                                      Value

  taskid          A unique ID for the compress task which is
                                                                         String     (None)       3 and later
                  obtained from start method.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.Compress&version=1&method=stop&
  taskid=%22FileStation_51CBB25CC31961FD%22



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code

      Code                                               Description

  1300          Failed to compress files/folders.

  1301          Cannot create the archive because the given archive name is too long.




105                                                              Copyright © Synology Inc. All Rights Reserved.
                                                                             Synology File Station Official API




SYNO.FileStation.BackgroundTask
Description
Get information regarding tasks of file operations which is run as the background process including copy, move,
delete, compress and extract tasks with non-blocking API/methods. You can use the status method to get more
information, or use the stop method to cancel these background tasks in individual API, such as
SYNO.FileStation.CopyMove API, SYNO.FileStation.Delete API, SYNO.FileStation.Extract API and
SYNO.FileStation.Compress API.


Overview
Availability: Since DSM 6.0

Version: 3


Method

 list
Description:

List all background tasks including copy, move, delete, compress and extract tasks.

Availability:

Since version 3.

Request:




106                                                              Copyright © Synology Inc. All Rights Reserved.
                                                                                  Synology File Station Official API


                                                                                          Default
      Parameter                   Description                        Value                            Availability
                                                                                           Value

                               Optional. Specify
                               how many
                               background tasks
  offset                       are skipped before      Integer                            0           3 and later
                               beginning to return
                               listed background
                               tasks.

                               Optional. Number
                               of background
  limit                        tasks requested. 0      Integer                            0           3 and later
                               indicates to list all
                               background tasks.

                               Optional. Specify
                               which information
                               of the background
                               task to sort on.
                               Options include:
  sort_by                      crtime: creation        crtime or finished                 crtime      3 and later
                               time of the
                               background task.
                               finished: Whether
                               the background
                               task is finished.

                               Optional. Specify
                               to sort ascending
                               or to sort
                               descending.
  sort_direction               Options include:        asc or desc                        asc         3 and later
                               asc: sort
                               ascending.
                               desc: sort
                               descending.

                               Optional. List
                               background tasks
                               with one or more
                               given API
                                                       SYNO.FileStation.CopyMove,
                               name(s),
  api_filter                                           SYNO.FileStation.Delete,
                               separated by                                               (None)      3 and later
                                                       SYNO.FileStation.Extract or
                               commas "," and
                                                       SYNO.FileStation.Compress
                               around brackets. If
                               not given, all
                               background tasks
                               are listed.


Example:

 GET /webapi/entry.cgi?api=SYNO.FileStation.BackgroundTask&version=3&method=list



Response:

<data>   object definitions:




107                                                                    Copyright © Synology Inc. All Rights Reserved.
                                                                              Synology File Station Official API


   Parameter                     Type                           Description                      Availability

  total               Integer                    Total number of background tasks.              3 and later

  offset              Integer                    Requested offset.                              3 and later

  tasks                <JSON-Style Array>        Array of <background task> objects.            3 and later

<background task>    object definition:

        Parameter                  Type                        Description                        Availability

  api                           String        Requested API name.                                 3 and later

  version                       String        Requested API version.                              3 and later

  method                        String        Requested API method.                               3 and later

  taskid                        String        A requested unique ID for the background task.      3 and later

  finished                      Boolean       Whether or not the background task is finished.     3 and later

                                               <params> object. Requested parameters in
  params                        JSON-Style
                                              JSON format according to start method of            3 and later
                                Object
                                              individual API of the background task.

  path                                        A requested path according to start method
                                String                                                            3 and later
                                              of individual API of the background task.

                                              A number of processed files according to the
  processed_num                 Interger      response of status method of individual API         3 and later
                                              of the background task.

                                              A processed byte size according to the
  processed_size                Interger      response of status method of individual API         3 and later
                                              of the background task.

                                              A processing file path according to the
  processing_path               String        response of status method of individual API         3 and later
                                              of the background task.

                                              A total number/byte size according to the
                                              response of status method of individual API
  total                         Interger                                                          3 and later
                                              of the background task. If API doesn't support
                                              it, the value is always -1.

                                              A progress value whose range between 0~1
  progress                                    according to the response of status method of
                                Double                                                            3 and later
                                              individual API of the background task. If API
                                              doesn't support it, the value is always 0.

                                 <favorite    A unique ID according to the response of
  taskid                        additional>    start method of individual API of the              3 and later
                                object        background task.

<params>   object definition:

Requested parameters in JSON format. Please refer to start method in each API.

Example:




108                                                               Copyright © Synology Inc. All Rights Reserved.
                                                                           Synology File Station Official API


 {
      "tasks": [
          {
               "api": "SYNO.FileStation.CopyMove",
               "crtime": 1372926088,
               "finished": true,
               "method": "start",
               "params": {
                    "accurate_progress": true,
                    "dest_folder_path": "/video/test",
                    "overwrite": true,
                    "path": [
                         "/video/test2/test.avi"
                    ],
                    "remove_src": false
               },
               "path": "/video/test2/test.avi",
               "processed_size": 12800,
               "processing_path": "/video/test2/test.avi",
               "progress": 1,
               "taskid": "FileStation_51D53088860DD653",
               "total": 12800,
               "version": 1
          },
          {
               "api": "SYNO.FileStation.Compress",
               "crtime": 1372926097,
               "finished": true,
               "method": "start",
               "params": {
                    "dest_file_path": "/video/test/test.zip",
                    "format": "zip",
                    "level": "",
                    "mode": "",
                    "password": "",
                    "path": [
                         "/video/test/test.avi"
                    ]
               },
               "progress": 0,
               "taskid": "FileStation_51D53091A82CD948",
               "total": -1,
               "version": 1
          },
          {
               "api": "SYNO.FileStation.Extract",
               "crtime": 1372926103,
               "finished": true,
               "method": "start",
               "params": {
                    "create_subfolder": false,
                    "dest_folder_path": "/video/test",
                    "file_path": [
                         "/video/test/test.zip"
                    ],
                    "keep_dir": true,
                    "overwrite": false
               },
               "progress": 1,
               "taskid": "FileStation_51D530978633C014",
               "total": -1,
               "version": 1
          },
          {
               "api": "SYNO.FileStation.Delete",




109                                                             Copyright © Synology Inc. All Rights Reserved.
                                                                                   Synology File Station Official API

                "crtime": 1372926110,
                "finished": true,
                "method": "start",
                "params": {
                     "accurate_progress": true,
                     "path": [
                         "/video/test/test.avi"
                     ]
                },
                "path": "/video/test/test.avi",
                "processed_num": 1,
                "processing_path": "/video/test/test.avi",
                "progress": 1,
                "taskid": "FileStation_51D5309EE1E10BD9",
                "total": 1,
                "version": 1
           }
      ],
      "offset": 0,
      "total": 4
  }




 clear_finished
Description:

Delete all finished background tasks.

Availability:

Since version 3.

Request:

                                                                                           Default
  Parameter                              Description                            Value                  Availability
                                                                                            Value

                     Unique IDs of finished copy, move, delete,
  taskid             compress or extract tasks. Specify multiple task
                                                                                String     (None)      3 and later
                     IDs by "," and around brackets. If it's not given, all
                     finished tasks are deleted.


Example:

  GET /webapi/entry.cgi?api=SYNO.FileStation.BackgroundTask&version=3&method=clear_finished



Response:

No specific response. It returns an empty success response if completed without error.


API Error Code
No specific API error codes.




110                                                                     Copyright © Synology Inc. All Rights Reserved.
                                                  Synology File Station Official API




Appendix A: Release Notes

Version 2023.03
     Fix minor bugs


Version 2021.03
     Update API for DSM 7.0 release
     Fix minor bugs


Version 2016.03
     Update API for DSM 6.0 release


Version 2013.08
     Initial release




111                                    Copyright © Synology Inc. All Rights Reserved.


---

[返回目录](README.md)
