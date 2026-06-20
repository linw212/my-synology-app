# Developer_Guide_to_File_Hosting_Module

## 文档信息
- **来源**: 群晖官方文档
- **提取时间**: 2026-06-20 22:15:19

## 内容摘要
> Synology Download Station Developer Guide to File Hosting Module
> 
> 
> 
> 
>   Synology Download Station
>                           Developer Guide to
>                          File Hosting Module
> 
> 
> 
> 
> 2011-10-28
> 
> 
> 
> 
> 2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.
> 
>                                                          1
> Synology Download Station Developer Guide to File Hosting Module
> 
> 
>                                        United States and other          modification, extension, or
>                                        countries.                       addition to this warranty.
> 
>                                        Marvell is registered            Some states do not allow the
> Synology Inc.                          trademarks of Marvell            exclusion or limitation of
>                                        Semiconductor, Inc. or its       implied warranties or liability
> ® 2011 Synology Inc.                   subsidiaries in the United       for incidental or consequential
>                                        States and other countries.      damages, so the above
> All rights reserved.                                                    limitation or exclusion may not
>                                        Freescale is registered          apply to you. This warranty
> No part of this publication may        trademarks of Freescale          gives you specific legal rights,
> be reproduced, stored in a             Semiconductor, Inc. or its       and you may also have other
> retrieval system, or transmitted,      subsidiaries in the United       rights which vary from state to
> in any form or by any means,           States and other countries.      state.
> mechanical, electronic,
> photocopying, recording, or            Other products and company
> otherwise, without prior written       names mentioned herein are
> permission of Synology Inc.,           trademarks of their respective
> with the following exceptions:         holders.
> Any person is hereby
> authorized to store                    Even though Synology has
> documentation on a single              reviewed this document,
> computer for personal use only         SYNOLOGY MAKES NO
> and to print copies of                 WARRANTY OR
> documentation for personal             REPRESENTATION, EITHER
> use provided that the                  EXPRESS OR IMPLIED,
> documentation contains                 WITH RESPECT TO THIS
> Synology’s copyright notice.           DOCUMENT, ITS QUALITY,
>                                        ACCURACY,
> The Synology logo is a                 MERCHANTABILITY, OR
> trademark of Synology Inc.             FITNESS FOR A
>                                        PARTICULAR PURPOSE. AS
> No licenses, express or implied,       A RESULT, THIS DOCUMENT
> are granted with respect to any        IS PROVIDED “AS IS,” AND
> of the technology described in         YOU, THE READER, ARE
> this document. Synology                ASSUMING THE ENTIRE
> retains all intellectual property      RISK AS TO ITS QUALITY
> rights associated with the             AND ACCURACY. IN NO
> technology described in this           EVENT WILL SYNOLOGY BE
> document. This document is             LIABLE FOR DIRECT,
> intended to assist application         INDIRECT, SPECIAL,
> developers to develop                  INCIDENTAL, OR
> applications only for                  CONSEQUENTIAL
> Synology-labeled computers.            DAMAGES RESULTING
>                                        FROM ANY DEFECT OR
> Every effort has been made to
>                                        INACCURACY IN THIS
> ensure that the information in
>                                        DOCUMENT, even if advised
> this document is accurate.
>                                        of the possibility of such
> Synology is not responsible for
>                                        damages.
> typographical errors.
>                                        THE WARRANTY AND
> Synology Inc.
>                                        REMEDIES SET FORTH
>                                        ABOVE ARE EXCLUSIVE
> 3F-3, No. 106, Chang-An W.
>                                        AND IN LIEU OF ALL
> Rd. Taipei 103, Taiwan
>                                        OTHERS, ORAL OR
> Synology and the Synology              WRITTEN, EXPRESS OR
> logo are trademarks of                 IMPLIED. No Synology dealer,
> Synology Inc., registered in the       agent, or employee is
>                                        authorized to make any
> 
> 2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.
> 
>                                                          2
> Synology Download Station File Hosting Module Development Guide
> 
> 
> 
> Table of Contents
> Introduction ................................................................................................................................ 4
> 

## 完整内容

Synology Download Station Developer Guide to File Hosting Module




  Synology Download Station
                          Developer Guide to
                         File Hosting Module




2011-10-28




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         1
Synology Download Station Developer Guide to File Hosting Module


                                       United States and other          modification, extension, or
                                       countries.                       addition to this warranty.

                                       Marvell is registered            Some states do not allow the
Synology Inc.                          trademarks of Marvell            exclusion or limitation of
                                       Semiconductor, Inc. or its       implied warranties or liability
® 2011 Synology Inc.                   subsidiaries in the United       for incidental or consequential
                                       States and other countries.      damages, so the above
All rights reserved.                                                    limitation or exclusion may not
                                       Freescale is registered          apply to you. This warranty
No part of this publication may        trademarks of Freescale          gives you specific legal rights,
be reproduced, stored in a             Semiconductor, Inc. or its       and you may also have other
retrieval system, or transmitted,      subsidiaries in the United       rights which vary from state to
in any form or by any means,           States and other countries.      state.
mechanical, electronic,
photocopying, recording, or            Other products and company
otherwise, without prior written       names mentioned herein are
permission of Synology Inc.,           trademarks of their respective
with the following exceptions:         holders.
Any person is hereby
authorized to store                    Even though Synology has
documentation on a single              reviewed this document,
computer for personal use only         SYNOLOGY MAKES NO
and to print copies of                 WARRANTY OR
documentation for personal             REPRESENTATION, EITHER
use provided that the                  EXPRESS OR IMPLIED,
documentation contains                 WITH RESPECT TO THIS
Synology’s copyright notice.           DOCUMENT, ITS QUALITY,
                                       ACCURACY,
The Synology logo is a                 MERCHANTABILITY, OR
trademark of Synology Inc.             FITNESS FOR A
                                       PARTICULAR PURPOSE. AS
No licenses, express or implied,       A RESULT, THIS DOCUMENT
are granted with respect to any        IS PROVIDED “AS IS,” AND
of the technology described in         YOU, THE READER, ARE
this document. Synology                ASSUMING THE ENTIRE
retains all intellectual property      RISK AS TO ITS QUALITY
rights associated with the             AND ACCURACY. IN NO
technology described in this           EVENT WILL SYNOLOGY BE
document. This document is             LIABLE FOR DIRECT,
intended to assist application         INDIRECT, SPECIAL,
developers to develop                  INCIDENTAL, OR
applications only for                  CONSEQUENTIAL
Synology-labeled computers.            DAMAGES RESULTING
                                       FROM ANY DEFECT OR
Every effort has been made to
                                       INACCURACY IN THIS
ensure that the information in
                                       DOCUMENT, even if advised
this document is accurate.
                                       of the possibility of such
Synology is not responsible for
                                       damages.
typographical errors.
                                       THE WARRANTY AND
Synology Inc.
                                       REMEDIES SET FORTH
                                       ABOVE ARE EXCLUSIVE
3F-3, No. 106, Chang-An W.
                                       AND IN LIEU OF ALL
Rd. Taipei 103, Taiwan
                                       OTHERS, ORAL OR
Synology and the Synology              WRITTEN, EXPRESS OR
logo are trademarks of                 IMPLIED. No Synology dealer,
Synology Inc., registered in the       agent, or employee is
                                       authorized to make any

2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         2
Synology Download Station File Hosting Module Development Guide



Table of Contents
Introduction ................................................................................................................................ 4

File Hosting Module for Download Station ................................................................................ 4

      File Hosting Module Content .............................................................................................. 4


      Built-in Plug-in Parsing Helper Variables ......................................................................... 14


      Pack the .Host Module ..................................................................................................... 15


Apply Your File Hosting Module............................................................................................... 15

Restricted Runtime Environment ............................................................................................. 17

      Minimal Privilege .............................................................................................................. 17


      Restricted File Access ...................................................................................................... 17


Document Revision History ..................................................................................................... 18




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                                      3
Synology Download Station File Hosting Module Development Guide




Introduction

On Synology DiskStation with DiskStation Manager 3.2 (hereafter DSM 3.2) and onward, 3rd-party
developers are allowed to develop file hosting modules for Download Station to download files with either
a paid or free account.
This document is to provide some guidelines on how to develop file hosting modules for Download
Station. Developers are advised to have prior programming experience with PHP before reading this
document.




File Hosting Module for Download Station

File Hosting Module Content
Users are allowed to install file hosting modules on Download Station with .host file extension. A host
module is actually a normal unix tgz or tar.gz archive. For example, if you have a host module named
megaupload.host, after extracting the module, you will see the following files in the current directory:

    DiskStation> tar zxf megaupload.host

    DiskStation> ls -l

    -rwxr-xr-x          1 root          root                 230 Feb   1 11:46 INFO

    -rwxr-xr-x          1 root          root                 414 Feb   1 11:46 host.php


INFO
This is a mandatory file for module configuration. It defines the name of the module and describes how to
locate the actual host module to perform download procedures.

host.php
This is a php module which performs download procedures when host.php is being loaded by Download
Station.




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         4
Synology Download Station File Hosting Module Development Guide



INFO Content
The content of INFO is UTF-8 encoded JSON format and usually looks like this:

    {

    "name": "megaupload",

    "hostprefix": "megaupload.com",

    "displayname": "Megaupload",

    "version": "1.0",

    "authentication": "yes",

    "module": "megaupload.php",

    "class": "SynoFileHostingMegaupload",

    "description": "Premium or free account supported."

    }

    {

    "name": "youtube",

    "hostprefix": "youtube.com,youtu.be",

    "displayname": "YouTube",

    "version": "1.0",

    "authentication": "no",

    "module": "youtube.php",

    "class": "SynoFileHostingYoutube",

    "description": "Public video downloading supported."

    }


Table 1. INFO file definition
 Key                   Description                                                                       Remark

 name                  Unique name of the file hosting module among all Download Station modules.        Mandatory
                       If the name is duplicate, the host cannot be installed.

 hostprefix            If the web address typed in here conforms to hostprefix format, the module will   Mandatory
                       download the files whose url matches that of the address.

 displayname           Descriptions of the module displayed in the file hosting settings of Download     Optional
                       Station

 Key                   Description                                                                       Remark


2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         5
Synology Download Station File Hosting Module Development Guide



 version               Version number of the file hosting module.                              Mandatory

 authentication        Check if the file hosting module needs to be authenticated.             Mandatory

 module                Filename of PHP module. Usually it is host.php, but you can use other   Mandatory
                       filenames.

 class                 Unique PHP class name among all file hosting modules.                   Mandatory

 description           Descriptions shown in the file hosting settings of Download Station.    Optional



Host.php
host.php is the PHP script that defines a PHP class performing download procedures . This class should
include a constrictor and two mandatory methods which are used to communicate with the file hosting
module for Download Station. Details of these two mandatory methods are explained in Table
2 “Mandatory methods in host.php and arguments”.
The content of host.php should be like this:




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         6
Synology Download Station File Hosting Module Development Guide



    <?php

    /* Copyright (c) 2011 Synology Inc. All rights reserved. */




    class SynoFileHostingMegaupload {

      private $Url;

      private $Username;

      private $Password;

      private $HostInfo;

      private $MEGAUPLOAD_COOKIE = '/tmp/megaupload.cookie';

      private $MEGAUPLOAD_LOGIN_URL =

    'http://www.megaupload.com/?c=login&setlang=en';

      private $MEGAUPLOAD_ACCOUNT_URL =

    'http://www.megaupload.com/?c=account&setlang=en';

      private $MEGAUPLOAD_PREMIUM_ACCOUNT_KEYWORD = 'premium';

      private $MEGAUPLOAD = 'megaupload';




      public function __construct($Url, $Username, $Password, $HostInfo) {

             $this->Url = $Url;

             $this->Username = $Username;

             $this->Password = $Password;

             $this->HostInfo = $HostInfo;

      }




      //This function returns download url.

      public function GetDownloadInfo() {

             $ret = FALSE;




             $VerifyRet = $this->Verify(FALSE);




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         7
Synology Download Station File Hosting Module Development Guide



             if (LOGIN_FAIL == $VerifyRet) {

                   $ret = $this->DownloadWaiting(FALSE);

             } else if (USER_IS_FREE == $VerifyRet) {

                   $ret = $this->DownloadWaiting(TRUE);

             } else {

                   $ret = $this->DownloadPremium($this->CookieValue);

             }

             if (file_exists($this->MEGAUPLOAD_COOKIE)) {

                   unlink($this->MEGAUPLOAD_COOKIE);

             }




             return     $ret;

      }




      //This function verifies and returns account type.

    public function Verify($ClearCookie)

      {

             $ret = LOGIN_FAIL;




             $this->CookieValue = FALSE;

             if (!empty($this->Username) && !empty($this->Password)) {

                   $this->CookieValue = $this->MegauploadLogin($this->Username,

    $this->Password);

             }




             if (FALSE == $this->CookieValue) {

                   goto End;

             }

             if ($this->IsFreeAccount()) {

2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         8
Synology Download Station File Hosting Module Development Guide



                   $ret = USER_IS_FREE;

             } else {

                   $ret = USER_IS_PREMIUM;

             }

    End:

             if ($ClearCookie && file_exists($this->MEGAUPLOAD_COOKIE)) {

                   unlink($this->MEGAUPLOAD_COOKIE);

             }

             return $ret;

      }




      //This function performs login action.

      private function MegauploadLogin($Username, $Password) {

             $ret = FALSE;

             //Save cookie file

             $PostData = array('login'=>'1',

                                       'redir'=>'1',

                                       'username'=>$this->Username,

                                       'password'=>$this->Password);

             $queryUrl = $this->MEGAUPLOAD_LOGIN_URL;




             $PostData = http_build_query($PostData);

             $curl = curl_init();

             curl_setopt($curl, CURLOPT_SSL_VERIFYPEER, FALSE);

             curl_setopt($curl, CURLOPT_USERAGENT,

    DOWNLOAD_STATION_USER_AGENT);

             curl_setopt($curl, CURLOPT_POST, TRUE);

             curl_setopt($curl, CURLOPT_POSTFIELDS, $PostData);

             curl_setopt($curl, CURLOPT_COOKIEJAR, $this->MEGAUPLOAD_COOKIE);

2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         9
Synology Download Station File Hosting Module Development Guide



             curl_setopt($curl, CURLOPT_HEADER, TRUE);

             curl_setopt($curl, CURLOPT_RETURNTRANSFER, TRUE);

             curl_setopt($curl, CURLOPT_URL, $queryUrl);

             $LoginInfo = curl_exec($curl);

             curl_close($curl);

             if (FALSE != $LoginInfo && file_exists($this->MEGAUPLOAD_COOKIE)) {

                   $ret = parse_cookiefile($this->MEGAUPLOAD_COOKIE);

                   if (!empty($ret['user'])) {

                          $ret = $ret['user'];

                   } else {

                          $ret = FALSE;

                   }

             }




             return $ret;

      }

      //This function acquires the download url with a free account.

      private function DownloadWaiting($IsLoadCookie)

      {

             $DownloadInfo = FALSE;

             $page = $this->DownloadParsePage($IsLoadCookie);




             if (FALSE != $page) {

                   preg_match('/http:\/\/(.*)" class="down_butt1"/', $page,

    $urlmatch);

                   preg_match('/Unfortunately, the link you have clicked is not

    available./', $page, $nofile);

                   if (!empty($nofile[0])) {

                          $DownloadInfo[DOWNLOAD_ERROR] = ERR_FILE_NO_EXIST;


2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         10
Synology Download Station File Hosting Module Development Guide



                   }

                   preg_match('/count=(.*);/', $page, $countmatch);

                   if (isset($urlmatch[1])) {

                          $Href = 'http://'.$urlmatch[1];

                          $DownloadInfo[DOWNLOAD_URL] = trim($Href);

                   }

                   if (isset($countmatch[1])) {

                          $DownloadInfo[DOWNLOAD_COUNT] = trim($countmatch[1]);

                   }

                   $DownloadInfo[INFO_NAME] = trim($this->HostInfo[INFO_NAME]);

             }

             return $DownloadInfo;

      }

      private function DownloadParsePage($IsLoadCookie)

      {

             $Option = array();




             $curl = curl_init();

             curl_setopt($curl, CURLOPT_SSL_VERIFYPEER, FALSE);

             curl_setopt($curl, CURLOPT_USERAGENT,

    DOWNLOAD_STATION_USER_AGENT);

             if ($IsLoadCookie) {

                   curl_setopt($curl, CURLOPT_COOKIEFILE,

    $this->MEGAUPLOAD_COOKIE);

             }

             curl_setopt($curl, CURLOPT_RETURNTRANSFER, TRUE);

             curl_setopt($curl, CURLOPT_URL, $this->Url.'&setlang=en');

             $ret = curl_exec($curl);

             curl_close($curl);


2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         11
Synology Download Station File Hosting Module Development Guide




             return $ret;

      }




      private function IsFreeAccount()

      {

             $ret = TRUE;




             $curl = curl_init();

             curl_setopt($curl, CURLOPT_SSL_VERIFYPEER, FALSE);

             curl_setopt($curl, CURLOPT_USERAGENT,

    DOWNLOAD_STATION_USER_AGENT);

             curl_setopt($curl, CURLOPT_COOKIEFILE, $this->MEGAUPLOAD_COOKIE);

             curl_setopt($curl, CURLOPT_RETURNTRANSFER, TRUE);

             curl_setopt($curl, CURLOPT_URL, $this->MEGAUPLOAD_ACCOUNT_URL);

             $AccountRet = curl_exec($curl);

             curl_close($curl);




             $replace        = array("\r\n", "\n", "\r");

             $AccountRet = str_replace($replace,'',$AccountRet);

             preg_match('/Account type:(.*)<\/b>/', $AccountRet, $match);

             if (isset($match[0])) {

                   $compare = strtolower($match[0]);

                   if (strstr($compare,

    $this->MEGAUPLOAD_PREMIUM_ACCOUNT_KEYWORD)) {

                          $ret = FALSE;

                   }

             }

             return $ret;


2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         12
Synology Download Station File Hosting Module Development Guide



      }

      //This function get premium download url.

      private function DownloadPremium($CookieValue) {

             $DownloadID = $this->GetMegauploadDownloadID($this->Url);

             if (FALSE == $DownloadID) {

                   return FALSE;

             }

             $page = $this->DownloadParsePage($IsLoadCookie);

             if (FALSE != $page) {

                   preg_match('/Unfortunately, the link you have clicked is not

    available./', $page, $nofile);

                   if (!empty($nofile[0])) {

                          $DownloadInfo[DOWNLOAD_ERROR] = ERR_FILE_NO_EXIST;

                   }

             }

             if (empty($DownloadInfo[DOWNLOAD_ERROR])) {

                   $returl =

    'http://www.megaupload.com/mgr_dl.php?d='.$DownloadID.'&u='.$CookieValu

    e;

                   $DownloadInfo = array();

                   $DownloadInfo[DOWNLOAD_URL] = trim($returl);

             }

             return $DownloadInfo;

      }

      //This function get megaupload download ID.

      private function GetMegauploadDownloadID($Url) {

             $ret = FALSE;

             preg_match('/\?d=([a-zA-Z0-9]+)/', $Url, $DownloadID);

             if (!empty($DownloadID[1])) {



2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         13
Synology Download Station File Hosting Module Development Guide



                   $ret = $DownloadID[1];

             }




             return $ret;

        }




    }




    ?>


Table 2. Mandatory methods in host.php and arguments
Method                Argument                                Description

constructor             $Url, $Username, $Password,            Allow the url typed in by users as well as the info,
                        $HostInfo                              account, and password of the file hosting services
                                                               to be acquired by the module.

GetDownloadInfo         N/A                                    Return the actual download link. wget will
                                                               download files from the url which
                        Return the actual download link.
                                                               GetDownloadInfo returns.

Verify                  $ClearCookie:                          Implement the method to verify users’ account and
                                                               password.
                        Check if the cookie file should be
                        cleared after authentication.



Built-in Plug-in Parsing Helper Variables
Some of the built-in helper variables are defined in
/usr/syno/synoman/webman/modules/DownloadStation/common.php. They can be used by every
host.php and are introduced as follows:

    define('LOGIN_FAIL', 4);

    define('USER_IS_FREE', 5);

    define('USER_IS_PREMIUM', 6);

    define('ERR_FILE_NO_EXIST', 114);

    define('ERR_REQUIRED_PREMIUM', 115);

    define('ERR_NOT_SUPPORT_TYPE', 116);

    define('DOWNLOAD_STATION_USER_AGENT', "Mozilla/4.0 (compatible; MSIE 6.1;

    Windows XP)");

    define('DOWNLOAD_URL', 'downloadurl'); // Real download url

2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         14
Synology Download Station File Hosting Module Development Guide



    define('DOWNLOAD_FILENAME', 'filename'); // Saved file name

    define('DOWNLOAD_COUNT', 'count'); // Number of seconds to wait

    define('DOWNLOAD_ISQUERYAGAIN', 'isqueryagain'); // 1: Use the original url

    query from the user again. 2: Use php output url query again.

    define('DOWNLOAD_ISPARALLELDOWNLOAD', 'isparalleldownload');//Task can

    download parallel flag.

    define('DOWNLOAD_COOKIE', 'cookiepath');




Pack the .Host Module
Module developers can use the following command to pack the .host module:

    linux> tar zcf myhost.host INFO host.php




Apply Your File Hosting Module

When the .dlm module is completed, follow the steps below to add it to your Download Station.
1 In Download Station, click the icon for Setting.




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         15
Synology Download Station File Hosting Module Development Guide


2 In Setting page, click Add under the File Hosting tab.




3 Specify the path of your .host file and click Add to add the file hosting to the list.




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         16
Synology Download Station File Hosting Module Development Guide


4 The file hosting module is added to the list.
  Click OK to confirm. Now you can download the links from the newly added file hosting module.




Restricted Runtime Environment

PHP scripts in the file hosting module for Download Station are run within a very restricted environment
in order to protect DiskStation from malicious scripts. The following restrictions apply to any PHP scripts
run by Download Station.


Minimal Privilege
Download Station file hosting module is run using "nobody" privilege.


Restricted File Access
Download Station file hosting module cannot access files in shared folders and system configuration
directories.




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         17
Synology Download Station File Hosting Module Development Guide




Document Revision History

This table describes the changes to the Synology Download Station Developer Guide to File Hosting
Module.
           Date            Note

           2011-10-12      First creation of this document
           2011-10-28      Official release




2011-10-28 | ® 2011 Synology Inc. All Rights Reserved.

                                                         18


---

[返回目录](README.md)
